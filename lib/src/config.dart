/// Run configuration passed from the command line to the test process.
///
/// Pure Dart: no Flutter imports, so the command line tool can use it.
library;

import 'dart:convert';
import 'dart:io';

/// Version of this package, written to the manifest.
const String kToolVersion = '0.2.1';

/// Environment variable naming the JSON file that holds a [RunConfig].
const String kConfigEnv = 'SCREEN_CATALOG_CONFIG';

/// Options for one run. Every field has a default, so `flutter test
/// test/screen_catalog.dart` works without the command line tool.
class RunConfig {
  /// Creates a configuration.
  const RunConfig({
    this.out = 'build/screen_catalog',
    this.screens = const [],
    this.requests = const [],
    this.fullPage = false,
    this.fullPageMax = 20000,
    this.states = const [],
    this.themes = const ['light', 'dark'],
    this.devices = const ['phone'],
    this.locales = const [],
    this.textScales = const [1.0],
    this.frame = false,
    this.statusBar = false,
    this.baseline,
    this.threshold = 0.0,
    this.changedFiles,
    this.store = const [],
    this.captionPosition = 'top',
    this.storeBackground = const ['#101418', '#26323F'],
    this.network = false,
    this.images = 'auto',
    this.imageCache = '.dart_tool/screen_catalog/http_cache',
    this.listOnly = false,
    this.stubPlugins = true,
    this.gitSha = '',
    this.flutterVersion = '',
    this.packageName = '',
    this.catalogPath = 'test/screen_catalog.dart',
    this.target = '',
    this.dartDefines = const [],
    this.cliStartMs,
    this.spawnMs,
    this.jobs = '1',
    this.incremental = false,
    this.externalInputs = '',
  });

  /// Reads a configuration from JSON, ignoring unknown keys.
  factory RunConfig.fromJson(Map<String, Object?> j) {
    List<String> strings(String k, List<String> d) =>
        (j[k] as List?)?.map((e) => '$e').toList() ?? d;
    return RunConfig(
      out: j['out'] as String? ?? 'build/screen_catalog',
      screens: strings('screens', const []),
      requests: (j['requests'] as List? ?? const [])
          .map((e) => (e as Map).cast<String, Object?>())
          .toList(),
      fullPage: j['full_page'] == true,
      fullPageMax: (j['full_page_max'] as num?)?.toDouble() ?? 20000,
      states: strings('states', const []),
      themes: strings('themes', const ['light', 'dark']),
      devices: strings('devices', const ['phone']),
      locales: strings('locales', const []),
      textScales: (j['text_scales'] as List?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          const [1.0],
      frame: j['frame'] == true,
      statusBar: j['status_bar'] == true,
      baseline: j['baseline'] as String?,
      threshold: (j['threshold'] as num?)?.toDouble() ?? 0.0,
      changedFiles: (j['changed_files'] as List?)?.map((e) => '$e').toList(),
      store: strings('store', const []),
      captionPosition: j['caption_position'] as String? ?? 'top',
      storeBackground:
          strings('store_background', const ['#101418', '#26323F']),
      network: j['network'] == true,
      images: j['images'] as String? ?? 'auto',
      imageCache:
          j['image_cache'] as String? ?? '.dart_tool/screen_catalog/http_cache',
      listOnly: j['list_only'] == true,
      stubPlugins: j['stub_plugins'] != false,
      gitSha: j['git_sha'] as String? ?? '',
      flutterVersion: j['flutter_version'] as String? ?? '',
      packageName: j['package_name'] as String? ?? '',
      catalogPath: j['catalog_path'] as String? ?? 'test/screen_catalog.dart',
      target: j['target'] as String? ?? '',
      dartDefines: strings('dart_defines', const []),
      cliStartMs: j['cli_start_ms'] as int?,
      spawnMs: j['spawn_ms'] as int?,
      jobs: '${j['jobs'] ?? '1'}',
      incremental: j['incremental'] == true,
      externalInputs: j['external_inputs'] as String? ?? '',
    );
  }

  /// Reads the file named by [kConfigEnv], or returns the defaults.
  factory RunConfig.fromEnvironment() {
    final path = Platform.environment[kConfigEnv];
    if (path == null || path.isEmpty) return const RunConfig();
    final file = File(path);
    if (!file.existsSync()) {
      throw StateError('$kConfigEnv points at a missing file: $path');
    }
    return RunConfig.fromJson(
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
    );
  }

  /// Output directory (frames, manifest, contact sheet, gallery).
  final String out;

  /// Requested shard concurrency, or auto.
  final String jobs;

  /// Reuse successful unchanged screens from the previous manifest.
  final bool incremental;

  /// Contents of CLI definition files, included in incremental fingerprints.
  final String externalInputs;

  /// Screen ids to render. Empty means every screen.
  final List<String> screens;

  /// Named requests serialized as JSON objects.
  final List<Map<String, Object?>> requests;

  /// Expand vertical scrollable content before capture.
  final bool fullPage;

  /// Maximum logical height of a full-page frame.
  final double fullPageMax;

  /// State ids to render. Empty means `default` only; `all` means every state.
  final List<String> states;

  /// `light`, `dark` or both.
  final List<String> themes;

  /// Device ids, see `Device.builtIn`.
  final List<String> devices;

  /// Locale tags such as `en-US`. Empty means the test default (`en-US`).
  final List<String> locales;

  /// Text scale factors, for example `[1.0, 1.3]`.
  final List<double> textScales;

  /// Draw a generic device bezel and status bar around each frame.
  final bool frame;

  /// Draw only the status bar on each frame.
  final bool statusBar;

  /// Directory of earlier frames to compare against.
  final String? baseline;

  /// Share of differing pixels (0 to 1) above which a frame counts as changed.
  final double threshold;

  /// When set, render only screens whose sources depend on these files.
  final List<String>? changedFiles;

  /// Store targets, see `StoreTarget`. Empty turns store mode off.
  final List<String> store;

  /// `top` or `bottom`.
  final String captionPosition;

  /// One colour for a flat ground or two for a vertical gradient.
  final List<String> storeBackground;

  /// Allow real HTTP (network images, downloaded fonts). Off by default.
  final bool network;

  /// Image resolution mode: auto, off or fetch. Network takes precedence.
  final String images;

  /// Directory for downloaded image bytes and metadata.
  final String imageCache;

  /// Write the screen list to the manifest and render nothing.
  final bool listOnly;

  /// Answer calls to plugins that have no host side instead of failing.
  final bool stubPlugins;

  /// Commit recorded in the manifest.
  final String gitSha;

  /// Flutter version recorded in the manifest.
  final String flutterVersion;

  /// Name of the app package, used to resolve imports for `--changed`.
  final String packageName;

  /// Path of the catalog file, relative to the app root.
  final String catalogPath;

  /// Entry file given with `--target`, recorded in the manifest.
  final String target;

  /// `KEY=VALUE` pairs passed to `flutter test`, recorded in the manifest.
  final List<String> dartDefines;

  /// CLI entry wall-clock timestamp in milliseconds since epoch.
  final int? cliStartMs;

  /// Test process launch wall-clock timestamp in milliseconds since epoch.
  final int? spawnMs;

  /// JSON form, the inverse of [RunConfig.fromJson].
  Map<String, Object?> toJson() => {
        'out': out,
        'jobs': jobs,
        'incremental': incremental,
        'external_inputs': externalInputs,
        'screens': screens,
        'requests': requests,
        'full_page': fullPage,
        'full_page_max': fullPageMax,
        'states': states,
        'themes': themes,
        'devices': devices,
        'locales': locales,
        'text_scales': textScales,
        'frame': frame,
        'status_bar': statusBar,
        'baseline': baseline,
        'threshold': threshold,
        'changed_files': changedFiles,
        'store': store,
        'caption_position': captionPosition,
        'store_background': storeBackground,
        'network': network,
        'images': images,
        'image_cache': imageCache,
        'list_only': listOnly,
        'stub_plugins': stubPlugins,
        'git_sha': gitSha,
        'flutter_version': flutterVersion,
        'package_name': packageName,
        'catalog_path': catalogPath,
        'target': target,
        'dart_defines': dartDefines,
        'cli_start_ms': cliStartMs,
        'spawn_ms': spawnMs,
      };
}
