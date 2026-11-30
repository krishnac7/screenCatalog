/// Platform channel recording and layer-preserving stand-ins.
library;

import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../compose.dart' as compose;
import '../model.dart';
import '../render.dart';
import 'media.dart';
import 'map_adapters.dart';
import 'placeholder.dart';

/// Records native view types while answering Flutter's host protocol.
class PlatformViewRecorder {
  /// Types indexed by the id supplied at creation.
  final Map<int, String> types = {};

  /// Answers either platform view channel with StandardMethodCodec envelopes.
  Future<ByteData?> handle(String channel, ByteData? message) async {
    const codec = StandardMethodCodec();
    if (message == null) return codec.encodeSuccessEnvelope(null);
    final call = codec.decodeMethodCall(message);
    final args = call.arguments;
    Object? reply;
    if (call.method == 'create' && args is Map) {
      final id = args['id'] as int;
      types[id] = args['viewType'] as String;
      if (debugDefaultTargetPlatformOverride == TargetPlatform.android &&
          args['hybrid'] != true) {
        reply = id;
      }
    } else if (call.method == 'resize' && args is Map) {
      reply = {
        'width': (args['width'] as num).toDouble(),
        'height': (args['height'] as num).toDouble()
      };
    }
    return codec.encodeSuccessEnvelope(reply);
  }
}

/// Loads user pictures once per run, before synchronous layer painting.
Future<void> loadStandInImages(RenderSession session) async {
  for (final rule in session.catalog.media.platformViews) {
    final path = rule.image;
    if (path == null || session.standInImages.containsKey(path)) continue;
    session.standInImages[path] =
        await compose.decodeImage(File(path).readAsBytesSync());
  }
}

/// Replaces native layers without moving overlays above or below them.
int paintStandIns(RenderRepaintBoundary boundary, RenderSession session,
    FrameSpec spec, FrameResult result) {
  var count = 0;
  final mapWidgets = mapWidgetsForViews(boundary);
  final replaced = <int>{};
  void walk(ContainerLayer parent) {
    final children = <Layer>[];
    var changed = false;
    for (Layer? layer = parent.firstChild;
        layer != null;
        layer = layer.nextSibling) {
      if (layer is ContainerLayer) walk(layer);
      if (layer is! PlatformViewLayer && layer is! TextureLayer) {
        children.add(layer);
        continue;
      }
      final id = layer is PlatformViewLayer
          ? layer.viewId
          : (layer as TextureLayer).textureId;
      final rect = layer is PlatformViewLayer
          ? layer.rect
          : (layer as TextureLayer).rect;
      final type = session.platformViews.types[id] ?? 'texture $id';
      PlatformViewStandIn? selected;
      for (final rule in session.catalog.media.platformViews) {
        if (mediaMatches(rule.viewType, type)) {
          selected = rule;
          break;
        }
      }
      final rule = selected ??
          PlatformViewStandIn(
              map: RegExp(
                      'google_maps|mapbox|apple_maps|maplibre|here_sdk|yandex',
                      caseSensitive: false)
                  .hasMatch(type));
      final info = PlatformViewInfo(
          id: id,
          viewType: type,
          rect: rect,
          dark: spec.dark,
          mapWidget: mapWidgets[id]);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..save()
        ..clipRect(rect);
      String how;
      int? markers;
      if (rule.image != null) {
        final image = session.standInImages[rule.image]!;
        paintImage(canvas: canvas, rect: rect, image: image, fit: BoxFit.cover);
        how = 'stand-in-image';
      } else if (rule.paint != null) {
        rule.paint!(canvas, rect, info);
        how = 'stand-in-custom';
      } else if (rule.map) {
        paintGeneratedMap(canvas, rect, seed: mediaSeed(type), dark: spec.dark);
        markers = paintMapMarkers(canvas, rect, info.mapWidget);
        how = 'stand-in-map';
      } else {
        _placeholder(canvas, rect, type, spec.dark);
        how = 'stand-in';
      }
      final label =
          rule.label ?? (rule.map ? 'map stand-in' : '$type stand-in');
      if (label.isNotEmpty) _label(canvas, rect, label, corner: true);
      canvas.restore();
      children.add(PictureLayer(rect)..picture = recorder.endRecording());
      result.media.add({
        if (markers != null) 'markers': markers,
        if (markers != null) 'marker_source': 'GoogleMap widget',
        'kind': 'platform_view',
        'view_type': type,
        'how': how,
        'rect': [rect.left, rect.top, rect.width, rect.height]
      });
      count++;
      replaced.add(id);
      changed = true;
    }
    if (changed) {
      // Keep handles while detaching so original pictures are not disposed.
      final handles = [for (final child in children) LayerHandle<Layer>(child)];
      parent.removeAllChildren();
      for (final handle in handles) {
        parent.append(handle.layer!);
        handle.layer = null;
      }
    }
  }

  // ignore: invalid_use_of_protected_member
  final root = boundary.debugLayer;
  if (root is ContainerLayer) walk(root);
  if (count > 0) {
    result.warnings.add('$count platform view(s) drawn as stand-ins');
  }
  void check(RenderObject object) {
    final name = object.runtimeType.toString();
    if (const [
      'RenderAndroidView',
      'RenderUiKitView',
      'RenderAppKitView',
      'PlatformViewRenderBox'
    ].contains(name)) {
      int? id;
      try {
        final dynamic view = object;
        id = view.controller.viewId as int;
      } on Object catch (_) {
        try {
          final dynamic view = object;
          id = view.viewId as int;
        } on Object catch (_) {/* SDK-dependent accessor. */}
      }
      if (id != null ? !replaced.contains(id) : count == 0) {
        result.warnings
            .add('platform view $name did not paint; no stand-in drawn');
      }
    }
    object.visitChildren(check);
  }

  check(boundary);
  return count;
}

void _label(Canvas canvas, Rect rect, String text, {bool corner = false}) {
  final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
      fontFamily: 'Roboto',
      fontSize: 12,
      textAlign: corner ? TextAlign.left : TextAlign.center))
    ..pushStyle(ui.TextStyle(color: const Color(0xFF626972)))
    ..addText(text);
  final paragraph = builder.build()
    ..layout(ui.ParagraphConstraints(
        width: (rect.width - 12).clamp(1, double.infinity)));
  canvas.drawParagraph(
      paragraph,
      Offset(rect.left + 6,
          corner ? rect.top + 6 : rect.center.dy - paragraph.height / 2));
  paragraph.dispose();
}

void _placeholder(Canvas canvas, Rect rect, String type, bool dark) {
  canvas.drawRect(rect, Paint()..color = Color(dark ? 0xFF22262B : 0xFFE9EBEE));
  final line = Paint()
    ..color = const Color(0xFFBFC4CA)
    ..strokeWidth = 1;
  canvas.drawRect(rect.deflate(.5), line..style = PaintingStyle.stroke);
  for (var x = rect.left - rect.height; x < rect.right; x += 48) {
    canvas.drawLine(Offset(x, rect.bottom), Offset(x + rect.height, rect.top),
        line..color = const Color(0x22626972));
  }
  _label(canvas, rect, '$type\nstand-in, not rendered');
}

/// Draws seeded schematic geography, never a claim about the real location.
void paintGeneratedMap(Canvas canvas, Rect rect,
    {required int seed, required bool dark}) {
  canvas.save();
  canvas.clipRect(rect);
  canvas.translate(rect.left, rect.top);
  final w = rect.width, h = rect.height;
  canvas.drawRect(Rect.fromLTWH(0, 0, w, h),
      Paint()..color = Color(dark ? 0xFF303B36 : 0xFFE8EAE3));
  final water = Path()
    ..moveTo(w * .7, 0)
    ..cubicTo(w * .4, h * .3, w * .95, h * .6, w * .65, h)
    ..lineTo(w, h)
    ..lineTo(w, 0)
    ..close();
  canvas.drawPath(
      water, Paint()..color = Color(dark ? 0xFF355269 : 0xFFB5D0E8));
  final park = Paint()..color = Color(dark ? 0xFF3E5540 : 0xFFC8D9BC);
  canvas.drawRect(Rect.fromLTWH(w * .12, h * .12, w * .24, h * .22), park);
  canvas.drawRect(Rect.fromLTWH(w * .45, h * .65, w * .15, h * .2), park);
  final road = Paint()
    ..color = Color(dark ? 0xFF69716A : 0xFFFFFFFF)
    ..strokeWidth = 5
    ..style = PaintingStyle.stroke;
  for (var i = 0; i < 3; i++) {
    final offset = ((seed >> (i * 4)) & 15) / 100;
    canvas.drawPath(
        Path()
          ..moveTo(0, h * (.2 + i * .25))
          ..lineTo(w * (.3 + offset), h * (.3 + i * .2))
          ..lineTo(w, h * (.1 + i * .3)),
        road);
  }
  canvas.restore();
}
