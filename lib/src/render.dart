/// Mounts one screen inside `flutter test` and writes its picture.
library;

import 'dart:io';
import 'package:flutter/material.dart' show CircleAvatar, Ink;
import 'media/http.dart';
import 'media/media.dart';
import 'media/platform_views.dart';
import 'media/plugin_channels.dart';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'compose.dart';
import 'config.dart';
import 'fonts.dart';
import 'model.dart';
import 'png.dart';
import 'stores.dart';
import 'step_runner.dart';
import 'full_page.dart';
import 'shard.dart';

/// What happened to one frame.
class FrameResult {
  /// Creates a result for [spec].
  FrameResult(this.spec);

  /// Restores a shard result against the original frame plan.
  factory FrameResult.fromJson(FrameSpec spec, Map<String, Object?> j) {
    final r = FrameResult(spec)
      ..reused = j['reused'] == true
      ..file = j['file'] as String? ?? ''
      ..framed = j['framed'] as String? ?? ''
      ..pixels = j['pixels'] as String? ?? ''
      ..milliseconds = j['ms'] as int? ?? 0
      ..hash = j['hash'] as String? ?? ''
      ..digest = j['digest'] as String? ?? ''
      ..landedOn = j['landed_on'] as String? ?? '';
    r.strip = j['strip'] as String? ?? '';
    r.logicalHeight = (j['logical_height'] as num?)?.toDouble();
    r.steps.addAll((j['steps'] as List? ?? []).cast<Map<String, Object?>>());
    r.media.addAll((j['media'] as List? ?? []).cast<Map<String, Object?>>());
    r.errors.addAll((j['errors'] as List).cast<String>());
    r.warnings.addAll((j['warnings'] as List).cast<String>());
    r.store.addAll((j['store'] as List? ?? []).cast<Map<String, Object?>>());
    r.phases.addAll((j['phases_us'] as Map? ?? {}).cast<String, int>());
    final diff = j['diff'] as Map?;
    r.diffRatio = (diff?['ratio'] as num?)?.toDouble();
    r.baselineMissing = diff?['baseline_missing'] == true;
    r.diffFile = diff?['file'] as String? ?? '';
    r.diffChangedPixels = (diff?['changed_pixels'] as num?)?.toInt();
    final rawBbox = diff?['bbox'];
    if (rawBbox is Map) {
      r.diffBbox = rawBbox.map((k, v) => MapEntry('$k', (v as num).toInt()));
    }
    r.baselineDimensionMismatch = diff?['dimension_mismatch'] == true;
    return r;
  }

  /// Stable digest of the RGBA pixels.
  String hash = '';

  /// Fingerprint of the screen inputs for incremental rendering.
  String digest = '';

  /// Whether this record was carried from the previous run.
  bool reused = false;

  /// Measured frame subphases in microseconds.
  final Map<String, int> phases = {};

  /// The frame that was asked for.
  final FrameSpec spec;

  /// Path of the picture, relative to the output directory. Empty when no
  /// picture could be written.
  String file = '';

  /// Path of the framed picture (status bar, bezel), or empty.
  String framed = '';

  /// Relative path of the left-to-right step strip.
  String strip = '';

  /// Expanded logical height, or null for ordinary frames.
  double? logicalHeight;

  /// `1206x2622`.
  String pixels = '';

  /// Wall time for this frame.
  int milliseconds = 0;

  /// Problems that make the picture untrustworthy: exceptions while building,
  /// an error widget on screen, a route that could not be opened.
  final List<String> errors = [];

  /// Things worth a look that do not invalidate the picture: layout
  /// overflow, images that failed to load, timers left running.
  final List<String> warnings = [];

  /// Image and native-view provenance for this frame.
  final List<Map<String, Object?>> media = [];

  /// Where a route screen ended up, as far as the tool can tell.
  String landedOn = '';

  /// Share of pixels that differ from the baseline, or null without one.
  double? diffRatio;

  /// Count of pixels that differ from the baseline, when compared.
  int? diffChangedPixels;

  /// Tight bounding box `{x, y, w, h}` of differing pixels, if any.
  Map<String, int>? diffBbox;

  /// Path of the difference picture, or empty.
  String diffFile = '';

  /// Whether the baseline had this frame.
  bool baselineMissing = false;

  /// Whether the baseline image size differs from this frame (cross-viewport).
  bool baselineDimensionMismatch = false;

  /// Store images written from this frame.
  final List<Map<String, Object?>> store = [];

  /// Hash of the pixels, to spot frames that came out identical.
  int pixelHash = 0;

  /// Ordered step outcomes, including skipped steps after a failure.
  final List<Map<String, Object?>> steps = [];

  /// `ok` or `error`.
  String get status => errors.isEmpty && file.isNotEmpty ? 'ok' : 'error';

  /// JSON form used in the manifest.
  Map<String, Object?> toJson() => {
        'id': spec.id,
        'section': spec.screen.section,
        'steps': steps,
        if (strip.isNotEmpty) 'strip': strip,
        'hash': hash,
        if (logicalHeight != null) 'full_page': true,
        if (logicalHeight != null) 'logical_height': logicalHeight,
        if (spec.request != null) 'request': spec.request!.id,
        'screen': spec.screen.id,
        'state': spec.state.id,
        'theme': spec.theme,
        'device': spec.device.id,
        'locale': spec.locale,
        'text_scale': spec.textScale,
        'logical_viewport':
            '${spec.device.width.round()}x${spec.device.height.round()}',
        'pixel_ratio': spec.device.pixelRatio,
        'status': status,
        'file': file,
        if (framed.isNotEmpty) 'framed': framed,
        'pixels': pixels,
        'ms': milliseconds,
        if (digest.isNotEmpty) 'digest': digest,
        if (reused) 'reused': true,
        'phases_us': phases,
        if (spec.screen.location != null) 'location': spec.screen.location,
        if (landedOn.isNotEmpty) 'landed_on': landedOn,
        'errors': errors,
        'warnings': warnings,
        'media': media,
        if (diffRatio != null || baselineMissing)
          'diff': {
            'ratio': diffRatio,
            'baseline_missing': baselineMissing,
            if (diffFile.isNotEmpty) 'file': diffFile,
            if (diffChangedPixels != null) 'changed_pixels': diffChangedPixels,
            if (diffBbox != null) 'bbox': diffBbox,
            if (baselineDimensionMismatch) 'dimension_mismatch': true,
          },
        if (store.isNotEmpty) 'store': store,
      };
}

/// State shared by the frames of one run.
class RenderSession {
  /// Creates a session.
  RenderSession(this.catalog, this.config, {Map<String, String>? environment})
      : environment = environment ?? Platform.environment;

  /// Environment used for fetch policy; injectable for deterministic tests.
  final Map<String, String> environment;

  /// HTTP decisions made by this run.
  final List<MediaEvent> mediaEvents = [];

  /// Real-clock downloads awaiting completion.
  final List<Future<void>> pendingMedia = [];

  /// Run-level media policy warnings.
  final Set<String> mediaWarnings = {};

  /// Warnings accumulated during the current frame.
  final List<String> frameMediaWarnings = [];

  /// Fixture errors accumulated during the current frame.
  final List<String> mediaErrors = [];

  /// Native types recorded through platform channels.
  final PlatformViewRecorder platformViews = PlatformViewRecorder();

  /// Per-run media plugin protocol substitutes.
  final PluginChannels pluginChannels = PluginChannels();

  /// Decoded user pictures shared between frames.
  final Map<String, ui.Image> standInImages = {};

  /// The catalog being rendered.
  final ScreenCatalog catalog;

  /// The run configuration.
  final RunConfig config;

  /// Plugin channels that were answered with an empty reply.
  final Set<String> stubbedChannels = <String>{};

  /// Fonts loaded for the run.
  FontReport? fonts;

  /// Store targets attached to frames, by frame id.
  final Map<String, List<StoreTarget>> storeTargets = {};

  /// Position of each screen in the catalog, for store file names.
  final Map<String, int> screenOrder = {};
}

final GlobalKey _boundaryKey = GlobalKey(debugLabel: 'screen_catalog');

bool _isNoise(FlutterErrorDetails d) {
  final text = d.exceptionAsString();
  return text.contains('overflowed by') ||
      d.library == 'image resource service' ||
      text.contains('HTTP request failed') ||
      text.contains('Unable to load asset');
}

String _firstLine(Object? o) => '$o'.trim().split('\n').first;

Locale? _parseLocale(String tag) {
  if (tag.isEmpty) return null;
  final parts = tag.split(RegExp('[-_]'));
  if (parts.length >= 3) {
    return Locale.fromSubtags(
      languageCode: parts[0],
      scriptCode: parts[1],
      countryCode: parts[2],
    );
  }
  if (parts.length == 2) {
    return parts[1].length == 4
        ? Locale.fromSubtags(languageCode: parts[0], scriptCode: parts[1])
        : Locale(parts[0], parts[1]);
  }
  return Locale(parts[0]);
}

Widget _bareShell(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(color: const Color(0xFFFFFFFF), child: child),
    );

Future<void> _primeImages(
    WidgetTester tester, RenderSession session, FrameResult result) async {
  final seen = <ImageProvider>{};
  for (var round = 0; round < 4; round++) {
    var added = 0;
    await tester.runAsync(() async {
      await Future.wait(List<Future<void>>.of(session.pendingMedia));
      session.pendingMedia.clear();
    });
    await tester.pump();
    await tester.runAsync(() async {
      final pending = <Future<void>>[];
      void add(ImageProvider? provider, Element element) {
        if (provider == null || !seen.add(provider)) return;
        added++;
        pending.add(precacheImage(provider, element, onError: (e, s) {
          final warning = 'image did not load: $provider (${_firstLine('$e')})';
          if (!result.warnings.contains(warning)) result.warnings.add(warning);
        }));
      }

      void decoration(Decoration? value, Element e) {
        if (value is BoxDecoration) add(value.image?.image, e);
        if (value is ShapeDecoration) add(value.image?.image, e);
      }

      for (final e in find
          .byWidgetPredicate((w) => true, skipOffstage: false)
          .evaluate()) {
        final w = e.widget;
        if (w is Image) add(w.image, e);
        if (w is FadeInImage) {
          add(w.image, e);
          add(w.placeholder, e);
        }
        if (w is DecoratedBox) decoration(w.decoration, e);
        if (w is Container) {
          decoration(w.decoration, e);
          decoration(w.foregroundDecoration, e);
        }
        if (w is CircleAvatar) {
          add(w.backgroundImage, e);
          add(w.foregroundImage, e);
        }
        if (w is Ink) decoration(w.decoration, e);
      }
      await Future.wait(pending)
          .timeout(const Duration(seconds: 8), onTimeout: () => const <void>[]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump(const Duration(milliseconds: 100));
    if (added == 0) break;
  }
  await tester.pump(const Duration(milliseconds: 600));
}

String _routerLocation() {
  for (final e in find.byWidgetPredicate((w) => w is Router).evaluate()) {
    final value = (e.widget as Router).routeInformationProvider?.value;
    if (value != null) return value.uri.toString();
  }
  return '';
}

String _navigatorTop(WidgetTester tester) {
  final finder = find.byType(Navigator);
  if (finder.evaluate().isEmpty) return '';
  String? name;
  tester.state<NavigatorState>(finder.first).popUntil((route) {
    name = route.settings.name;
    return true;
  });
  return name ?? '';
}

Future<void> _settle(WidgetTester tester, FrameResult r, int pumps) async {
  final phase = Stopwatch()..start();
  for (var i = 0; i < pumps; i++) {
    await tester.pump(const Duration(milliseconds: 350));
    await tester.idle();
    final thrown = tester.takeException();
    if (thrown != null && r.errors.length < 12) {
      r.errors.add(_firstLine(thrown));
    }
  }
  r.phases['settle_us'] =
      (r.phases['settle_us'] ?? 0) + phase.elapsedMicroseconds;
}

/// Opens [location] the way the platform delivers a deep link.
Future<void> _openRoute(WidgetTester tester, String location) async {
  final message = const JSONMethodCodec().encodeMethodCall(
    MethodCall('pushRouteInformation', <String, Object?>{
      'location': location,
      'state': null,
    }),
  );
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    message,
    (ByteData? reply) {},
  );
  await tester.pump();
}

/// Renders one frame and returns what happened. Never throws for a problem
/// in the app under test: those are recorded on the result.
Future<FrameResult> renderFrame(
  WidgetTester tester,
  RenderSession session,
  FrameSpec spec,
) async {
  final catalog = session.catalog;
  final config = session.config;
  final result = FrameResult(spec);
  // ImageProvider caches are process-wide; a prior frame may have used a
  // different fixture or HTTP policy. Resolve anew so provenance stays local.
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  final mediaStart = session.mediaEvents.length;
  session.mediaErrors.clear();
  session.frameMediaWarnings.clear();
  final device = spec.device;
  final screen = spec.screen;
  final watch = Stopwatch()..start();
  final outDir = Directory(config.out);

  session.fonts ??= await tester.runAsync(ensureFontsLoaded);

  final dispatcher = tester.platformDispatcher;
  tester.view
    ..devicePixelRatio = device.pixelRatio
    ..physicalSize = Size(device.width, device.height) * device.pixelRatio
    ..padding = FakeViewPadding(
      top: device.safeTop * device.pixelRatio,
      bottom: device.safeBottom * device.pixelRatio,
    )
    ..viewPadding = FakeViewPadding(
      top: device.safeTop * device.pixelRatio,
      bottom: device.safeBottom * device.pixelRatio,
    );
  dispatcher
    ..platformBrightnessTestValue =
        spec.dark ? Brightness.dark : Brightness.light
    ..textScaleFactorTestValue = spec.textScale;
  final locale = _parseLocale(spec.locale);
  if (locale != null) {
    dispatcher
      ..localeTestValue = locale
      ..localesTestValue = [locale];
  }
  if (screen.location != null) {
    dispatcher.defaultRouteNameTestValue = screen.location!;
  }

  final shadowsWere = debugDisableShadows;
  debugDisableShadows = false;
  final bannerWas = WidgetsApp.debugAllowBannerOverride;
  WidgetsApp.debugAllowBannerOverride = false;
  debugDefaultTargetPlatformOverride = device.platform;
  final messenger = tester.binding.defaultBinaryMessenger;
  if (config.stubPlugins) {
    messenger.allMessagesHandler = (channel, handler, message) async {
      if (handler != null) return handler(message);
      if (channel == 'flutter/platform_views' ||
          channel == 'flutter/platform_views_2') {
        session.stubbedChannels.add(channel);
        return session.platformViews.handle(channel, message);
      }
      if (channel.startsWith('flutter/')) return null;
      session.stubbedChannels.add(channel);
      if (session.pluginChannels.supports(channel)) {
        return session.pluginChannels.handle(channel, message);
      }
      if (channel.startsWith('dev.flutter.pigeon.')) {
        return const StandardMessageCodec().encodeMessage(<Object?>[null]);
      }
      return const StandardMethodCodec().encodeSuccessEnvelope(null);
    };
  }
  final httpWere = HttpOverrides.current;
  final imageClientWas = debugNetworkImageHttpClientProvider;
  if (config.network) {
    HttpOverrides.global = null;
  } else if (config.images != 'off') {
    HttpOverrides.global = CatalogHttpOverrides(session);
  }
  debugNetworkImageHttpClientProvider = () => HttpClient();
  final onErrorWas = FlutterError.onError;
  FlutterError.onError = (details) {
    final line = _firstLine(details.exceptionAsString());
    if (_isNoise(details)) {
      if (result.warnings.length < 12 && !result.warnings.contains(line)) {
        result.warnings.add(line);
      }
    } else if (result.errors.length < 12 && !result.errors.contains(line)) {
      result.errors.add(line);
    }
  };

  try {
    await catalog.setUp?.call();
    await spec.state.setUp?.call();

    Widget child;
    if (screen.location != null) {
      child = catalog.app!();
    } else {
      child = (catalog.shell ?? _bareShell)(Builder(builder: screen.builder!));
    }
    if (spec.state.wrap != null) child = spec.state.wrap!(child);
    if (catalog.wrap != null) child = catalog.wrap!(child);

    await tester.pumpWidget(RepaintBoundary(key: _boundaryKey, child: child));
    await _settle(tester, result, 6);
    for (final hook in [catalog.afterMount, spec.state.afterMount]) {
      if (hook == null) continue;
      try {
        await hook(tester);
      } on Object catch (e) {
        result.errors.add('afterMount failed: ${_firstLine(e)}');
      }
      await _settle(tester, result, 4);
    }

    final location = screen.location;
    if (location != null) {
      var at = _routerLocation();
      if (at.isNotEmpty) {
        if (at != location) {
          await _openRoute(tester, location);
          await _settle(tester, result, 4);
          at = _routerLocation();
        }
      } else {
        at = _navigatorTop(tester);
        if (at != location && location != '/') {
          final finder = find.byType(Navigator);
          if (finder.evaluate().isNotEmpty) {
            try {
              // The route may be unknown to the app; that is reported below.
              // ignore: unawaited_futures
              tester.state<NavigatorState>(finder.first).pushNamed(location);
              await _settle(tester, result, 4);
            } on Object catch (e) {
              result.errors.add('could not open $location: ${_firstLine(e)}');
            }
            at = _navigatorTop(tester);
          }
        }
      }
      result.landedOn = at;
      if (at.isNotEmpty && at != location) {
        result.errors.add(
          'asked for $location, the app is showing $at (a redirect? give the '
          'state what the route needs, for example a signed-in user)',
        );
      }
    }

    if (screen.act != null) {
      try {
        await screen.act!(tester);
      } on Object catch (e) {
        result.errors.add('act failed: ${_firstLine(e)}');
      }
      await _settle(tester, result, 4);
    }
    final flow = <SheetCell>[];
    await runSteps(
        tester,
        screen.steps,
        StepSink(
            capture: (index, step) async {
              if (spec.request?.capture != 'each' && step.kind != 'capture') {
                return null;
              }
              await _primeImages(tester, session, result);
              await tester.pump(const Duration(milliseconds: 400));
              final boundary = _boundaryKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
              final file =
                  'frames/${spec.id}__step${index.toString().padLeft(2, '0')}.png';
              await tester.runAsync(() async {
                final image =
                    await _boundedCapture(boundary, device.pixelRatio);
                try {
                  final png = await pngOf(image);
                  File('${outDir.path}/$file')
                    ..parent.createSync(recursive: true)
                    ..writeAsBytesSync(png);
                  flow.add(SheetCell(
                      png: png,
                      title: '$index: ${step.describe()}',
                      detail: '',
                      error: result.errors.isNotEmpty));
                } finally {
                  image.dispose();
                }
              });
              return file;
            },
            records: result.steps,
            errors: result.errors,
            settle: () => _settle(tester, result, 4)));
    if (config.fullPage) {
      result.logicalHeight = await expandFullPage(tester, config.fullPageMax,
          () => _settle(tester, result, 4), result.warnings);
    }
    if (flow.isNotEmpty) {
      await tester.runAsync(() async {
        result.strip = 'strips/${spec.id}.png';
        File('${outDir.path}/${result.strip}')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(await contactSheet(flow,
              heading: spec.id, footer: '', singleRow: true));
      });
    }
    await _primeImages(tester, session, result);
    await tester.pump(const Duration(milliseconds: 400));

    final boundary = _boundaryKey.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;
    if (catalog.emojiFallback) {
      final patched = await tester.runAsync(() => applyEmojiFallback(boundary));
      if ((patched ?? 0) > 0) {
        // Lay out and paint again without a build, so no widget can rebuild
        // and put its original text back before the picture is taken.
        tester.binding.rootPipelineOwner
          ..flushLayout()
          ..flushCompositingBits()
          ..flushPaint();
      }
    }
    if (find.byType(ErrorWidget, skipOffstage: false).evaluate().isNotEmpty &&
        result.errors.isEmpty) {
      result.errors.add('an error widget is on screen');
    }
    final late = tester.takeException();
    if (late != null) result.errors.add(_firstLine(late));

    await tester.runAsync(() => loadStandInImages(session));
    paintStandIns(boundary, session, spec, result);
    await tester.runAsync(() async {
      final phase = Stopwatch()..start();
      final image = await _boundedCapture(boundary, device.pixelRatio);
      result.phases['raster_us'] = phase.elapsedMicroseconds;
      phase.reset();
      final rgba = await rgbaOf(image);
      result.phases['readback_us'] = phase.elapsedMicroseconds;
      phase.reset();
      final png = encodeRgbaPng(rgba, image.width, image.height);
      result.phases['png_us'] = phase.elapsedMicroseconds;
      phase.reset();
      result
        ..pixels = '${image.width}x${image.height}'
        ..hash = fnv64(rgba)
        ..pixelHash = int.parse(result.hash.substring(8), radix: 16)
        ..file = 'frames/${spec.id}.png';
      result.phases['hash_us'] = phase.elapsedMicroseconds;
      File('${outDir.path}/${result.file}')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(png);

      final targets = session.storeTargets[spec.id] ?? const <StoreTarget>[];
      final captioned =
          targets.any((t) => _caption(screen, spec.locale).isNotEmpty);
      ui.Image? bezel;
      if (!config.fullPage && (config.frame || captioned)) {
        bezel = await frameShot(image, rgba, device, bezel: true);
      }
      if (!config.fullPage && (config.frame || config.statusBar)) {
        final chrome = config.frame
            ? bezel!
            : await frameShot(image, rgba, device, bezel: false);
        result.framed = 'framed/${spec.id}.png';
        File('${outDir.path}/${result.framed}')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(await pngOf(chrome));
        if (!identical(chrome, bezel)) chrome.dispose();
      }
      for (final target in targets) {
        await _writeStore(session, result, target, image, rgba, bezel);
      }
      bezel?.dispose();
      await _compare(config, result, rgba, image.width, image.height);
      image.dispose();
    });
  } on Object catch (e) {
    result.errors.add(_firstLine(e));
  } finally {
    try {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(days: 40));
      final left = tester.takeException();
      if (left != null) {
        result.warnings.add('after capture: ${_firstLine(left)}');
      }
      await spec.state.tearDown?.call();
    } on Object catch (e) {
      result.warnings.add('teardown: ${_firstLine(e)}');
    }
    FlutterError.onError = onErrorWas;
    debugDisableShadows = shadowsWere;
    WidgetsApp.debugAllowBannerOverride = bannerWas;
    debugDefaultTargetPlatformOverride = null;
    messenger.allMessagesHandler = null;
    HttpOverrides.global = httpWere;
    debugNetworkImageHttpClientProvider = imageClientWas;
    result.media
        .addAll(session.mediaEvents.skip(mediaStart).map((e) => e.toJson()));
    result.errors.addAll(session.mediaErrors);
    result.warnings.addAll(session.frameMediaWarnings);
    tester.view.reset();
    dispatcher.clearAllTestValues();
  }
  watch.stop();
  result.milliseconds = watch.elapsedMilliseconds;
  return result;
}

String _caption(Screen screen, String locale) =>
    screen.captions[locale] ??
    screen.captions[locale.split(RegExp('[-_]')).first] ??
    screen.captions[''] ??
    '';

Future<void> _writeStore(
  RenderSession session,
  FrameResult result,
  StoreTarget target,
  ui.Image image,
  Uint8List rgba,
  ui.Image? framed,
) async {
  final config = session.config;
  final spec = result.spec;
  final locale = spec.locale.isEmpty ? 'en-US' : spec.locale;
  final caption = _caption(spec.screen, spec.locale);
  Uint8List pixels;
  var width = image.width;
  var height = image.height;
  if (caption.isNotEmpty && framed != null) {
    width = target.width;
    height = target.height;
    pixels = await storeImage(
      framed: framed,
      width: width,
      height: height,
      caption: caption,
      background: [for (final c in config.storeBackground) parseColor(c)],
      captionOnTop: config.captionPosition != 'bottom',
    );
  } else {
    pixels = rgba;
  }
  final order = (session.screenOrder[spec.screen.id] ?? 0) + 1;
  final name =
      '${order.toString().padLeft(2, '0')}_${spec.screen.id}_${target.id}.png';
  final rel = 'store/${target.folder.replaceAll('{locale}', locale)}/$name';
  File('${config.out}/$rel')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(encodeOpaquePng(pixels, width, height));
  final exact = width == target.width && height == target.height;
  if (!exact) {
    result.errors.add(
      'store image for ${target.id} is ${width}x$height, the store wants '
      '${target.width}x${target.height}',
    );
  }
  result.store.add({
    'target': target.id,
    'store': target.store,
    'locale': locale,
    'file': rel,
    'pixels': '${width}x$height',
    'captioned': caption.isNotEmpty,
    'alpha': false,
  });
}

Future<void> _compare(
  RunConfig config,
  FrameResult result,
  Uint8List rgba,
  int width,
  int height,
) async {
  final dir = config.baseline;
  if (dir == null || dir.isEmpty) return;
  final file = File('$dir/${result.spec.id}.png');
  if (!file.existsSync()) {
    result.baselineMissing = true;
    return;
  }
  final before = await decodeImage(file.readAsBytesSync());
  final beforeRgba = await rgbaOf(before);
  final same = before.width == width && before.height == height;
  before.dispose();
  if (!same) {
    result.baselineDimensionMismatch = true;
    result.diffRatio = 1;
    result.diffChangedPixels = width * height;
    return;
  }
  final diff = diffRgba(beforeRgba, rgba, width, height);
  result.diffRatio = diff.ratio;
  result.diffChangedPixels = diff.changedPixels;
  result.diffBbox = diff.bbox?.toJson();
  if (diff.picture != null && diff.ratio > config.threshold) {
    result.diffFile = 'diff/${result.spec.id}.png';
    File('${config.out}/${result.diffFile}')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(encodeOpaquePng(diff.picture!, width, height));
  }
}

Future<ui.Image> _boundedCapture(RenderRepaintBoundary boundary, double ratio) {
  final pixels = boundary.size.width * boundary.size.height * ratio * ratio;
  if (!ratio.isFinite ||
      ratio <= 0 ||
      !pixels.isFinite ||
      pixels <= 0 ||
      pixels > 40000000) {
    throw ArgumentError('capture exceeds the 40 megapixel output bound');
  }
  return boundary.toImage(pixelRatio: ratio);
}
