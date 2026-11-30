/// Pictures the tool draws itself with `dart:ui`: status bar, device bezel,
/// contact sheet and captioned store images. No image package is used.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show TargetPlatform;

import 'fonts.dart';
import 'model.dart';

/// Decodes PNG or JPEG bytes, optionally scaled down to [targetWidth].
Future<ui.Image> decodeImage(Uint8List bytes, {int? targetWidth}) async {
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: targetWidth);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// Straight RGBA bytes of [image].
Future<Uint8List> rgbaOf(ui.Image image) async {
  final data =
      await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  return data!.buffer.asUint8List();
}

/// PNG bytes of [image] (with an alpha channel).
Future<Uint8List> pngOf(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// Paints into a new image of [width] x [height] pixels.
Future<ui.Image> paintImage(
  int width,
  int height,
  void Function(ui.Canvas canvas) paint,
) async {
  if (width <= 0 || height <= 0 || width * height > 40000000) {
    throw ArgumentError('composed image exceeds the 40 megapixel output bound');
  }
  final recorder = ui.PictureRecorder();
  paint(ui.Canvas(recorder));
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

ui.Paragraph _text(
  String text, {
  required double size,
  required ui.Color color,
  required double maxWidth,
  ui.FontWeight weight = ui.FontWeight.w400,
  ui.TextAlign align = ui.TextAlign.left,
  int maxLines = 1,
  double? height,
}) {
  final builder = ui.ParagraphBuilder(
    ui.ParagraphStyle(
      fontFamily: kLabelFamily,
      fontSize: size,
      fontWeight: weight,
      textAlign: align,
      maxLines: maxLines,
      ellipsis: '…',
      height: height,
    ),
  )
    ..pushStyle(
      ui.TextStyle(
        color: color,
        fontFamily: kLabelFamily,
        fontFamilyFallback: const [kEmojiFamily],
        fontSize: size,
        fontWeight: weight,
        height: height,
      ),
    )
    ..addText(text);
  return builder.build()..layout(ui.ParagraphConstraints(width: maxWidth));
}

/// Parses `#RRGGBB` or `#AARRGGBB`.
ui.Color parseColor(String hex) {
  var h = hex.trim().replaceFirst('#', '');
  if (h.length == 6) h = 'FF$h';
  final value = int.tryParse(h, radix: 16);
  if (h.length != 8 || value == null) {
    throw FormatException('colour must be #RRGGBB or #AARRGGBB, got "$hex"');
  }
  return ui.Color(value);
}

double _luminance(int r, int g, int b) =>
    (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0;

/// Whether the top [rows] pixel rows of an RGBA buffer are dark on average.
bool topIsDark(Uint8List rgba, int width, int height, int rows) {
  final limit = math.max(1, math.min(rows, height));
  var sum = 0.0;
  var n = 0;
  for (var y = 0; y < limit; y += 4) {
    for (var x = 0; x < width; x += 8) {
      final i = (y * width + x) * 4;
      sum += _luminance(rgba[i], rgba[i + 1], rgba[i + 2]);
      n++;
    }
  }
  return n == 0 || sum / n < 0.5;
}

void _statusBar(ui.Canvas canvas, Device d, {required bool lightContent}) {
  final ink =
      lightContent ? const ui.Color(0xFFFFFFFF) : const ui.Color(0xFF111111);
  final fill = ui.Paint()..color = ink;
  final faint = ui.Paint()..color = ink.withAlpha(90);
  final ios = d.platform == TargetPlatform.iOS;
  final bar = d.safeTop <= 0 ? 24.0 : d.safeTop;
  final centre = ios && d.island ? bar * 0.52 : bar * 0.5;
  final inset = ios ? (d.island ? d.width * 0.085 : 16.0) : 18.0;
  final size = ios ? (d.island ? 17.0 : 13.0) : 14.0;
  final time = _text(
    ios ? '9:41' : '12:00',
    size: size,
    color: ink,
    maxWidth: 80,
    weight: ios ? ui.FontWeight.w600 : ui.FontWeight.w500,
  );
  canvas.drawParagraph(time, ui.Offset(inset, centre - time.height / 2));

  // Right-hand cluster, drawn right to left: battery, wifi, signal.
  var x = d.width - inset;
  const batteryW = 25.0;
  const batteryH = 12.0;
  final body = ui.RRect.fromRectAndRadius(
    ui.Rect.fromLTWH(x - batteryW, centre - batteryH / 2, batteryW, batteryH),
    const ui.Radius.circular(3.5),
  );
  canvas
    ..drawRRect(
      body,
      ui.Paint()
        ..color = ink.withAlpha(110)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1,
    )
    ..drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(
          x - batteryW + 2,
          centre - batteryH / 2 + 2,
          batteryW - 4,
          batteryH - 4,
        ),
        const ui.Radius.circular(2),
      ),
      fill,
    )
    ..drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(x + 1, centre - 2, 1.5, 4),
        const ui.Radius.circular(1),
      ),
      faint,
    );
  x -= batteryW + 7;

  // Wifi: three arcs from a point.
  final wifiCentre = ui.Offset(x - 8, centre + 5.5);
  for (var ring = 0; ring < 3; ring++) {
    final r = 3.0 + ring * 4.0;
    canvas.drawArc(
      ui.Rect.fromCircle(center: wifiCentre, radius: r),
      -math.pi * 0.75,
      math.pi * 0.5,
      false,
      ui.Paint()
        ..color = ink
        ..style = ui.PaintingStyle.stroke
        ..strokeCap = ui.StrokeCap.round
        ..strokeWidth = 2.2,
    );
  }
  x -= 16 + 7;

  // Signal: four bars of rising height.
  for (var bar4 = 0; bar4 < 4; bar4++) {
    final h = 4.0 + bar4 * 2.6;
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(x - 17 + bar4 * 4.6, centre + 6 - h, 3.2, h),
        const ui.Radius.circular(1),
      ),
      fill,
    );
  }

  if (ios && d.safeBottom > 0) {
    const w = 139.0;
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH((d.width - w) / 2, d.height - 13, w, 5),
        const ui.Radius.circular(2.5),
      ),
      fill,
    );
  }
}

/// Logical width of the bezel drawn around a framed picture.
const double kBezel = 14;

/// Draws the status bar on [shot], and with [bezel] a generic device body
/// around it. The result is transparent outside the body.
Future<ui.Image> frameShot(
  ui.Image shot,
  Uint8List rgba,
  Device d, {
  required bool bezel,
}) {
  final scale = d.pixelRatio;
  final margin = bezel ? kBezel : 0.0;
  final width = ((d.width + margin * 2) * scale).round();
  final height = ((d.height + margin * 2) * scale).round();
  final dark = topIsDark(
    rgba,
    shot.width,
    shot.height,
    (math.max(d.safeTop, 20) * scale).round(),
  );
  return paintImage(width, height, (canvas) {
    canvas.scale(scale);
    final screen = ui.Rect.fromLTWH(margin, margin, d.width, d.height);
    final radius = bezel ? d.cornerRadius : 0.0;
    if (bezel) {
      final body = ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(0, 0, d.width + margin * 2, d.height + margin * 2),
        ui.Radius.circular(radius + margin),
      );
      canvas
        ..drawRRect(body, ui.Paint()..color = const ui.Color(0xFF0C0C0E))
        ..drawRRect(
          body.deflate(1),
          ui.Paint()
            ..color = const ui.Color(0xFF3B3B41)
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
    }
    canvas
      ..save()
      ..clipRRect(
        ui.RRect.fromRectAndRadius(screen, ui.Radius.circular(radius)),
      )
      ..drawImageRect(
        shot,
        ui.Rect.fromLTWH(0, 0, shot.width.toDouble(), shot.height.toDouble()),
        screen,
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      )
      ..translate(margin, margin);
    _statusBar(canvas, d, lightContent: dark);
    if (bezel && d.island) {
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH((d.width - 124) / 2, 12, 124, 36),
          const ui.Radius.circular(18),
        ),
        ui.Paint()..color = const ui.Color(0xFF000000),
      );
    } else if (bezel && d.platform == TargetPlatform.android) {
      canvas.drawCircle(
        ui.Offset(d.width / 2, math.max(d.safeTop, 24) / 2),
        5.5,
        ui.Paint()..color = const ui.Color(0xFF000000),
      );
    }
    canvas.restore();
  });
}

/// One cell of a contact sheet.
class SheetCell {
  /// Creates a cell.
  const SheetCell({
    required this.png,
    required this.title,
    required this.detail,
    this.error = false,
    this.changed = false,
  });

  /// Picture bytes.
  final Uint8List png;

  /// First label line (the screen).
  final String title;

  /// Second label line (state, theme, device).
  final String detail;

  /// Outline the cell as failed.
  final bool error;

  /// Outline the cell as different from the baseline.
  final bool changed;
}

/// Draws every cell at thumbnail size on one sheet and returns PNG bytes.
Future<Uint8List> contactSheet(
  List<SheetCell> cells, {
  required String heading,
  required String footer,
  int thumbWidth = 300,
  bool singleRow = false,
}) async {
  const gap = 28.0;
  const labelHeight = 46.0;
  const headHeight = 76.0;
  const footHeight = 44.0;
  final wanted = math.sqrt(cells.length * 1.8).ceil().clamp(4, 8);
  final int columns =
      math.max(1, math.min(singleRow ? cells.length : wanted, cells.length));
  final thumbs = <ui.Image>[];
  for (final cell in cells) {
    thumbs.add(await decodeImage(cell.png, targetWidth: thumbWidth));
  }
  final rows = (cells.length / columns).ceil();
  final rowHeights = <double>[
    for (var r = 0; r < rows; r++)
      [
        for (var i = r * columns;
            i < math.min(cells.length, (r + 1) * columns);
            i++)
          thumbs[i].height.toDouble(),
      ].fold<double>(0, math.max),
  ];
  final width = (gap + columns * (thumbWidth + gap)).round();
  final height = (headHeight +
          rowHeights.fold<double>(0, (a, b) => a + b + labelHeight + gap) +
          footHeight)
      .round();
  const ground = ui.Color(0xFFF4F3EF);
  const ink = ui.Color(0xFF16181B);
  const quiet = ui.Color(0xFF6A6F76);
  final sheet = await paintImage(width, height, (canvas) {
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()..color = ground,
    );
    canvas.drawParagraph(
      _text(
        heading,
        size: 24,
        color: ink,
        maxWidth: width - gap * 2,
        weight: ui.FontWeight.w700,
      ),
      const ui.Offset(gap, 26),
    );
    var y = headHeight;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        final i = r * columns + c;
        if (i >= cells.length) break;
        final cell = cells[i];
        final image = thumbs[i];
        final x = gap + c * (thumbWidth + gap);
        final rect = ui.Rect.fromLTWH(
          x,
          y + (rowHeights[r] - image.height),
          image.width.toDouble(),
          image.height.toDouble(),
        );
        final rounded =
            ui.RRect.fromRectAndRadius(rect, const ui.Radius.circular(10));
        canvas
          ..save()
          ..clipRRect(rounded)
          ..drawRect(rect, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
          ..drawImage(image, rect.topLeft, ui.Paint())
          ..restore()
          ..drawRRect(
            rounded,
            ui.Paint()
              ..style = ui.PaintingStyle.stroke
              ..strokeWidth = cell.error || cell.changed ? 4 : 1
              ..color = cell.error
                  ? const ui.Color(0xFFC62828)
                  : cell.changed
                      ? const ui.Color(0xFFB26A00)
                      : const ui.Color(0x33000000),
          )
          ..drawParagraph(
            _text(
              cell.error ? '${cell.title}  (error)' : cell.title,
              size: 15,
              color: cell.error ? const ui.Color(0xFFC62828) : ink,
              maxWidth: thumbWidth.toDouble(),
              weight: ui.FontWeight.w700,
            ),
            ui.Offset(x, y + rowHeights[r] + 8),
          )
          ..drawParagraph(
            _text(
              cell.detail,
              size: 13,
              color: quiet,
              maxWidth: thumbWidth.toDouble(),
            ),
            ui.Offset(x, y + rowHeights[r] + 27),
          );
      }
      y += rowHeights[r] + labelHeight + gap;
    }
    canvas.drawParagraph(
      _text(footer, size: 13, color: quiet, maxWidth: width - gap * 2),
      ui.Offset(gap, height - footHeight + 6),
    );
  });
  final png = await pngOf(sheet);
  sheet.dispose();
  for (final t in thumbs) {
    t.dispose();
  }
  return png;
}

/// Draws a captioned store image of exactly [width] x [height] pixels: a
/// flat or gradient ground, [caption] above or below, and the framed
/// screenshot scaled to fit. Returns straight RGBA bytes.
Future<Uint8List> storeImage({
  required ui.Image framed,
  required int width,
  required int height,
  required String caption,
  required List<ui.Color> background,
  required bool captionOnTop,
}) async {
  final image = await paintImage(width, height, (canvas) {
    final full = ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    final paint = ui.Paint();
    if (background.length > 1) {
      paint.shader = ui.Gradient.linear(
        full.topCenter,
        full.bottomCenter,
        [background.first, background.last],
      );
    } else {
      paint.color = background.first;
    }
    canvas.drawRect(full, paint);
    final c = background.first;
    final lightInk = _luminance(
          (c.r * 255).round(),
          (c.g * 255).round(),
          (c.b * 255).round(),
        ) <
        0.55;
    final side = width * 0.075;
    final band = height * 0.17;
    final text = _text(
      caption,
      size: width * 0.062,
      color: lightInk ? const ui.Color(0xFFFFFFFF) : const ui.Color(0xFF14161A),
      maxWidth: width - side * 2,
      weight: ui.FontWeight.w700,
      align: ui.TextAlign.center,
      maxLines: 2,
      height: 1.16,
    );
    final textY = captionOnTop
        ? (band - text.height) / 2 + height * 0.022
        : height - band + (band - text.height) / 2 - height * 0.022;
    canvas.drawParagraph(text, ui.Offset(side, textY));
    final area = captionOnTop
        ? ui.Rect.fromLTRB(
            side, band + height * 0.015, width - side, height - height * 0.035)
        : ui.Rect.fromLTRB(
            side, height * 0.035, width - side, height - band - height * 0.015);
    final scale =
        math.min(area.width / framed.width, area.height / framed.height);
    final w = framed.width * scale;
    final h = framed.height * scale;
    final dst = ui.Rect.fromLTWH(
      area.left + (area.width - w) / 2,
      captionOnTop ? area.top : area.bottom - h,
      w,
      h,
    );
    canvas.drawImageRect(
      framed,
      ui.Rect.fromLTWH(0, 0, framed.width.toDouble(), framed.height.toDouble()),
      dst,
      ui.Paint()..filterQuality = ui.FilterQuality.high,
    );
  });
  final rgba = await rgbaOf(image);
  image.dispose();
  return rgba;
}
