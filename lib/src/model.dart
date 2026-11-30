/// The catalog a project writes: screens, states and devices.
library;

import 'package:flutter/widgets.dart';

import 'steps.dart';
import 'package:flutter_test/flutter_test.dart';

import 'media/media.dart';

/// Something done to a mounted screen before the picture is taken, such as
/// opening a sheet or scrolling.
typedef ScreenAction = Future<void> Function(WidgetTester tester);

/// Wraps the app or screen, for dependency overrides (a `ProviderScope`, a
/// `MultiProvider`, a `BlocProvider`, or nothing).
typedef ScreenWrapper = Widget Function(Widget child);

/// One screen to render.
@immutable
class Screen {
  /// A screen reached by a route of the real app. [ScreenCatalog.app] is
  /// mounted and [location] is opened the way a deep link would be, so the
  /// app's own router, theme and shell are in the picture.
  const Screen.route(
    this.id,
    String this.location, {
    this.act,
    this.sources = const [],
    this.captions = const {},
    this.steps = const [],
    this.tags = const [],
    this.section = '',
  }) : builder = null;

  /// A widget mounted directly inside [ScreenCatalog.shell]. Use it for
  /// screens a route cannot reach on its own (a step in a flow, a dialog).
  const Screen.widget(
    this.id,
    WidgetBuilder this.builder, {
    this.act,
    this.sources = const [],
    this.captions = const {},
    this.steps = const [],
    this.tags = const [],
    this.section = '',
  }) : location = null;

  /// Declarative actions run after [act].
  final List<Step> steps;

  /// Tags available to screen selectors.
  final List<String> tags;

  /// Overview and gallery grouping.
  final String section;

  /// Copies this screen while preserving its builder, hooks and metadata.
  Screen copyWith({String? id, List<Step>? steps}) => location != null
      ? Screen.route(id ?? this.id, location!,
          act: act,
          sources: sources,
          captions: captions,
          steps: steps ?? this.steps,
          tags: tags,
          section: section)
      : Screen.widget(id ?? this.id, builder!,
          act: act,
          sources: sources,
          captions: captions,
          steps: steps ?? this.steps,
          tags: tags,
          section: section);

  /// Short name, used in file names. Lower case, digits, `-` and `_`.
  final String id;

  /// Route location for [Screen.route].
  final String? location;

  /// Builder for [Screen.widget].
  final WidgetBuilder? builder;

  /// Runs after the screen settles and before capture.
  final ScreenAction? act;

  /// Files this screen is built from (`lib/...`). Used by `--changed`: the
  /// screen is rendered when a changed file is one of these or is imported,
  /// directly or indirectly, by one of them. Empty means `lib/main.dart`.
  final List<String> sources;

  /// Store caption per locale tag (`en-US`), with `''` as the fallback key.
  final Map<String, String> captions;
}

/// A named data state (default, empty, long text, error and so on).
@immutable
class ScreenState {
  /// Creates a state. [setUp] runs before the screen is mounted, [wrap] goes
  /// around it, [tearDown] runs after capture.
  const ScreenState(
    this.id, {
    this.setUp,
    this.wrap,
    this.afterMount,
    this.tearDown,
  });

  /// The state used when a catalog names none.
  static const ScreenState base = ScreenState('default');

  /// Short name, used in file names.
  final String id;

  /// Seeds fakes, registers services, sets a clock.
  final Future<void> Function()? setUp;

  /// Wraps the app or screen with overrides for this state.
  final ScreenWrapper? wrap;

  /// Runs once the app or screen is mounted and before a route is opened.
  /// Use it to get the app into this state through its own UI when nothing
  /// can be injected from outside: sign in, dismiss an intro.
  final ScreenAction? afterMount;

  /// Undoes [setUp].
  final Future<void> Function()? tearDown;
}

/// A device profile: logical size, pixel ratio, safe areas and platform.
@immutable
class Device {
  /// Creates a device.
  const Device(
    this.id, {
    required this.width,
    required this.height,
    required this.pixelRatio,
    this.safeTop = 0,
    this.safeBottom = 0,
    this.platform = TargetPlatform.iOS,
    this.cornerRadius = 0,
    this.island = false,
  });

  /// Identifier used on the command line and in file names.
  final String id;

  /// Logical width.
  final double width;

  /// Logical height.
  final double height;

  /// Physical pixels per logical pixel.
  final double pixelRatio;

  /// Top safe-area inset in logical pixels.
  final double safeTop;

  /// Bottom safe-area inset in logical pixels.
  final double safeBottom;

  /// Platform the app believes it runs on.
  final TargetPlatform platform;

  /// Screen corner radius used when a bezel is drawn.
  final double cornerRadius;

  /// Draw a pill-shaped sensor cutout when a bezel is drawn.
  final bool island;

  /// Output width in pixels.
  int get pixelWidth => (width * pixelRatio).round();

  /// Output height in pixels.
  int get pixelHeight => (height * pixelRatio).round();

  /// Devices available by id without declaring them.
  static const List<Device> builtIn = [
    Device(
      'phone',
      width: 402,
      height: 874,
      pixelRatio: 3,
      safeTop: 62,
      safeBottom: 34,
      cornerRadius: 55,
      island: true,
    ),
    Device(
      'phone-large',
      width: 440,
      height: 956,
      pixelRatio: 3,
      safeTop: 62,
      safeBottom: 34,
      cornerRadius: 60,
      island: true,
    ),
    Device('phone-small', width: 375, height: 667, pixelRatio: 2, safeTop: 20),
    Device(
      'tablet',
      width: 1032,
      height: 1376,
      pixelRatio: 2,
      safeTop: 24,
      safeBottom: 20,
      cornerRadius: 18,
    ),
    Device(
      'android',
      width: 412,
      height: 915,
      pixelRatio: 2.625,
      safeTop: 28,
      safeBottom: 24,
      platform: TargetPlatform.android,
      cornerRadius: 28,
    ),
    Device(
      'android-compact',
      width: 360,
      height: 640,
      pixelRatio: 3,
      safeTop: 24,
      platform: TargetPlatform.android,
    ),
    Device(
      'android-tablet',
      width: 720,
      height: 1280,
      pixelRatio: 2,
      safeTop: 24,
      platform: TargetPlatform.android,
      cornerRadius: 12,
    ),
    Device(
      'android-tablet-10',
      width: 1080,
      height: 1920,
      pixelRatio: 2,
      safeTop: 24,
      platform: TargetPlatform.android,
      cornerRadius: 12,
    ),
  ];
}

/// Everything the renderer needs to know about one app.
@immutable
class ScreenCatalog {
  /// Creates a catalog.
  const ScreenCatalog({
    required this.screens,
    this.app,
    this.shell,
    this.wrap,
    this.states = const [ScreenState.base],
    this.devices = const [],
    this.setUp,
    this.afterMount,
    this.emojiFallback = true,
    this.media = const CatalogMedia(),
  });

  /// Builds the app's root widget, the one passed to `runApp`. Required when
  /// any screen is a [Screen.route].
  final Widget Function()? app;

  /// Wraps a [Screen.widget] in an app shell (theme, localisation,
  /// navigator). Typically `(child) => MaterialApp(home: child, ...)`.
  final ScreenWrapper? shell;

  /// Wraps every screen in every state, outside [ScreenState.wrap].
  final ScreenWrapper? wrap;

  /// The screens.
  final List<Screen> screens;

  /// The states. The first is the default.
  final List<ScreenState> states;

  /// Extra devices, added to [Device.builtIn]. Same id replaces a built-in.
  final List<Device> devices;

  /// Runs once per frame before the state's own `setUp`.
  final Future<void> Function()? setUp;

  /// Runs once the app or screen is mounted, before [ScreenState.afterMount]
  /// and before a route is opened.
  final ScreenAction? afterMount;

  /// Add the host's colour emoji font as a last fallback to text that
  /// contains emoji or symbols, so they do not draw as boxes.
  final bool emojiFallback;

  /// Image fixtures and platform view substitutes.
  final CatalogMedia media;

  /// Looks a device up by id, catalog devices first.
  Device? device(String id) {
    for (final d in devices) {
      if (d.id == id) return d;
    }
    for (final d in Device.builtIn) {
      if (d.id == id) return d;
    }
    return null;
  }
}

/// One planned picture: a screen in a state, theme, device, locale and scale.
@immutable
class FrameSpec {
  /// Creates a frame specification.
  const FrameSpec({
    required this.screen,
    required this.state,
    required this.dark,
    required this.device,
    required this.locale,
    required this.textScale,
    this.storeTarget,
    this.request,
  });

  /// Request that produced this frame, when applicable.
  final ScreenRequest? request;

  /// The screen.
  final Screen screen;

  /// The state.
  final ScreenState state;

  /// Dark platform brightness.
  final bool dark;

  /// The device.
  final Device device;

  /// Locale tag, or empty for the test default.
  final String locale;

  /// Text scale factor.
  final double textScale;

  /// Set when this frame exists only to feed a store image.
  final String? storeTarget;

  /// `light` or `dark`.
  String get theme => dark ? 'dark' : 'light';

  /// File-safe identifier, unique within a run.
  String get id {
    final parts = <String>[screen.id, state.id, theme, device.id];
    if (locale.isNotEmpty) parts.add(locale);
    if (textScale != 1.0) parts.add('x${textScale.toStringAsFixed(2)}');
    return parts.join('__');
  }
}
