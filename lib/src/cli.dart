/// The `dart run screen_catalog` command. Pure Dart: it prepares a run,
/// starts `flutter test` on the catalog file and reports what came out.
library;

import 'dart:convert';
import 'dart:io';

import 'config.dart';
import 'output_safety.dart';
import 'discovery.dart';
import 'gallery.dart';
import 'inspect.dart';
import 'stores.dart';
import 'steps.dart';
import 'shard.dart';

/// Resolves [path] against [root] unless [path] is already absolute.
String resolveInputPath(String root, String path) =>
    File(path).isAbsolute ? path : '$root/$path';

/// Removes leftover `.screen_catalog_shard_*.dart` entries from a crashed run.
void cleanupStaleShardEntries(String projectDir) {
  final testDir = Directory('$projectDir/test');
  if (!testDir.existsSync()) return;
  final pattern = RegExp(r'^\.screen_catalog_shard_\d+\.dart$');
  for (final entity in testDir.listSync().whereType<File>()) {
    final name = entity.uri.pathSegments.last;
    if (pattern.hasMatch(name)) {
      entity.deleteSync();
    }
  }
}

/// Formats one manifest frame entry for `--json` CLI output with consistent
/// output-relative file paths resolved under [outRoot].
Map<String, Object?> jsonFrameForCli(Map<String, Object?> f, String outRoot) {
  String joinOut(Object? rel) {
    final s = rel?.toString() ?? '';
    if (s.isEmpty) return '';
    return '$outRoot/$s';
  }

  final rawDiff = f['diff'];
  Map<String, Object?>? diffOut;
  if (rawDiff is Map) {
    diffOut = rawDiff.cast<String, Object?>().map((k, v) => MapEntry(k, v));
    final diffFile = joinOut(diffOut['file']);
    if (diffFile.isNotEmpty) {
      diffOut['file'] = diffFile;
    }
  }

  final framed = joinOut(f['framed']);
  final strip = joinOut(f['strip']);
  final baselineFile = joinOut(f['baseline_file']);

  return {
    'id': f['id'],
    'steps': f['steps'],
    'hash': f['hash'],
    if (f['full_page'] == true) 'full_page': true,
    if (f['logical_height'] != null) 'logical_height': f['logical_height'],
    if (strip.isNotEmpty) 'strip': strip,
    if (f['request'] != null) 'request': f['request'],
    if (f['reused'] == true) 'reused': true,
    'screen': f['screen'],
    'state': f['state'],
    'theme': f['theme'],
    'device': f['device'],
    'status': f['status'],
    'file': joinOut(f['file']),
    if (framed.isNotEmpty) 'framed': framed,
    if (baselineFile.isNotEmpty) 'baseline_file': baselineFile,
    'errors': f['errors'],
    'warnings': f['warnings'],
    'media': f['media'],
    if (diffOut != null) 'diff': diffOut,
    if (f['store'] != null)
      'store': [
        for (final s in (f['store'] as List).cast<Map<String, Object?>>())
          {...s, 'file': joinOut(s['file'])},
      ],
  };
}

/// Exit codes. They are part of the interface: scripts and agents branch on
/// them.
abstract final class ExitCodes {
  /// Every planned frame was rendered without errors.
  static const int ok = 0;

  /// At least one frame has errors (an exception, an error widget, a route
  /// that could not be opened, a frame that never finished).
  static const int frameErrors = 1;

  /// Bad command line.
  static const int usage = 2;

  /// Nothing to render: no catalog could be made, the catalog is empty, or a
  /// filter matches nothing. The tool fails closed instead of reporting an
  /// empty success.
  static const int noScreens = 3;

  /// `--fail-on-diff` and at least one frame differs from the baseline.
  static const int differs = 4;

  /// `flutter test` could not run the catalog (it does not compile, Flutter
  /// was not found, the process crashed).
  static const int toolFailure = 5;
}

const String _usage = '''
Render the screens of a Flutter app to PNG inside `flutter test`.

Usage: dart run screen_catalog [screen ...] [options]
       dart run sc [screen ...] [options]    # short executable, same behaviour

After `dart pub global activate`, the commands are `screen_catalog` and `sc`
on your PATH (package name stays `screen_catalog`). On Windows PowerShell,
`sc` often resolves to the Service Control utility instead of this tool; use
`screen_catalog`, `dart pub global run screen_catalog`, or
`dart pub global run sc` when that happens.

First run: with no test/screen_catalog.dart, the tool reads lib/ for the
runApp(...) widget and for routes (go_router, MaterialApp routes,
onGenerateRoute), writes a starter catalog and renders it.

What to render
  --screens a,b              screen selectors (also accepted as positionals)
  --set FILE                 screen set and requests (JSON or YAML)
  --theme light|dark|both     default both
  --state a,b | all           default: the catalog's first state
  --device a,b                default phone (see --devices)
  --locale en-US,de-DE        default: the test locale
  --text-scale 1,1.3          default 1
  --changed                   only screens affected by files changed in git
  --base REF                  compare against REF for --changed (default HEAD)

Output
  --out DIR                   default build/screen_catalog
  --full-page                 expand vertical scrollable content
  --frame                     draw a device bezel and status bar
  --status-bar                draw only the status bar
  --json                      print one JSON object and nothing else
  --baseline DIR              compare with earlier frames, write differences
  --update-baseline           copy this run's frames into the baseline
  --fail-on-diff              exit 4 when a frame differs from the baseline
  --threshold 0.001           share of pixels allowed to differ (default 0)

Store screenshots
  --store ios,play            required sizes; or all, or ids (see --stores)
  --caption-position top|bottom
  --store-background '#101418,#26323F'   one colour or two for a gradient

Flavours and entry points
  --target lib/main_dev.dart  entry file whose runApp(...) the starter catalog
                              uses (default: the first one found, lib/main.dart
                              first). Pair with --catalog for one per flavour.
  --dart-define KEY=VALUE     passed to flutter test; may be repeated
  --dart-define-from-file F   passed to flutter test; may be repeated

Other
  --init                      write the starter catalog and stop
  --incremental               reuse unchanged screens; external data is untracked
  --jobs N|auto               experimental parallel shards (default 1)
  --list                      list the catalog's screens and stop
  --catalog PATH              default test/screen_catalog.dart
  --images auto|off|fetch     resolve image URLs (default: auto)
  --image-cache DIR           cached image directory
  --network                   allow real HTTP (network images, fetched fonts)
  --no-stub-plugins           let calls to missing plugins fail
  --flutter PATH              flutter executable (default: PATH, FLUTTER_ROOT)
  --devices, --stores         print the built-in tables
  --version, --help

Exit codes: 0 ok, 1 a frame has errors, 2 usage, 3 nothing to render,
4 differs from baseline (--fail-on-diff), 5 flutter test could not run.
''';

/// Parsed command line.
class CliOptions {
  /// Set file loaded relative to the app root.
  ScreenSet? screenSet;

  /// Screen ids given as positional arguments.
  final List<String> screens = [];

  /// Option values by long name (without `--`).
  final Map<String, String> values = {};

  /// Flags that were set.
  final Set<String> flags = {};

  /// Values of options that may be given more than once.
  final Map<String, List<String>> repeated = {};
}

const Set<String> _valueOptions = {
  'theme', 'state', 'device', 'locale', 'text-scale', 'base', 'out',
  'baseline', 'threshold', 'store', 'caption-position', 'store-background',
  'catalog', 'flutter', 'target', 'images', 'image-cache', 'screens',
  'set', 'jobs', //
};

const Set<String> _repeatedOptions = {'dart-define', 'dart-define-from-file'};

const Set<String> _flagOptions = {
  'changed', 'frame', 'status-bar', 'json', 'update-baseline', 'fail-on-diff',
  'init', 'list', 'network', 'no-stub-plugins', 'devices', 'stores',
  'version', 'help', 'full-page', 'incremental', //
};

/// Parses [args]. Throws [FormatException] with a message for the user.
CliOptions parseArgs(List<String> args) {
  final o = CliOptions();
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h') {
      o.flags.add('help');
    } else if (a.startsWith('--')) {
      final eq = a.indexOf('=');
      final name = a.substring(2, eq < 0 ? a.length : eq);
      if (_flagOptions.contains(name)) {
        if (eq >= 0) throw FormatException('--$name takes no value');
        o.flags.add(name);
      } else if (_valueOptions.contains(name) ||
          _repeatedOptions.contains(name)) {
        final String value;
        if (eq >= 0) {
          value = a.substring(eq + 1);
        } else if (i + 1 < args.length && !args[i + 1].startsWith('--')) {
          value = args[++i];
        } else {
          throw FormatException('--$name needs a value');
        }
        if (_repeatedOptions.contains(name)) {
          o.repeated.putIfAbsent(name, () => []).add(value);
        } else {
          o.values[name] = value;
        }
      } else {
        throw FormatException('unknown option --$name');
      }
    } else if (a.startsWith('-')) {
      throw FormatException('unknown option $a');
    } else {
      o.screens.addAll(a.split(',').where((s) => s.isNotEmpty));
    }
  }
  return o;
}

List<String> _csv(String? v) => v == null
    ? const []
    : v.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

/// Builds the run configuration from parsed options. Throws
/// [FormatException] for values that cannot be used.
RunConfig configFrom(
  CliOptions o, {
  String gitSha = '',
  String flutterVersion = '',
  String packageName = '',
  List<String>? changedFiles,
}) {
  if ((o.flags.contains('fail-on-diff') ||
          o.flags.contains('update-baseline')) &&
      !o.values.containsKey('baseline')) {
    throw const FormatException('baseline flags require --baseline');
  }
  final theme = o.values['theme'] ?? 'both';
  if (!const {'light', 'dark', 'both'}.contains(theme)) {
    throw FormatException('--theme must be light, dark or both, got "$theme"');
  }
  final scales = <double>[];
  for (final s in _csv(o.values['text-scale'])) {
    final v = double.tryParse(s);
    if (v == null || !v.isFinite || v <= 0 || v > 10) {
      throw FormatException('--text-scale needs positive numbers, got "$s"');
    }
    scales.add(v);
  }
  final threshold = double.tryParse(o.values['threshold'] ?? '0');
  if (threshold == null ||
      !threshold.isFinite ||
      threshold < 0 ||
      threshold > 1) {
    throw const FormatException('--threshold must be between 0 and 1');
  }
  final position = o.values['caption-position'] ?? 'top';
  if (position != 'top' && position != 'bottom') {
    throw const FormatException('--caption-position must be top or bottom');
  }
  final store = _csv(o.values['store']);
  try {
    StoreTarget.resolve(store);
  } on ArgumentError catch (e) {
    throw FormatException('${e.message}');
  }
  final background = _csv(o.values['store-background']);
  for (final c in background) {
    if (!RegExp(r'^#?([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').hasMatch(c)) {
      throw FormatException(
          '--store-background colours must be #RRGGBB, got "$c"');
    }
  }
  for (final define in o.repeated['dart-define'] ?? const <String>[]) {
    if (!define.contains('=') || define.startsWith('=')) {
      throw FormatException('--dart-define needs KEY=VALUE, got "$define"');
    }
  }
  resolveJobs(o.values['jobs'] ?? '1', frames: 0, cores: 1);
  final devices = _csv(o.values['device']);
  final images = o.values['images'] ?? 'auto';
  if (!const ['auto', 'off', 'fetch'].contains(images)) {
    throw const FormatException('--images must be auto, off or fetch');
  }
  final set = o.screenSet;
  final selectors = [...o.screens, ..._csv(o.values['screens'])];
  return RunConfig(
    jobs: o.values['jobs'] ?? '1',
    incremental: o.flags.contains('incremental'),
    out: o.values['out'] ?? 'build/screen_catalog',
    screens: selectors.isEmpty ? set?.screens ?? const [] : selectors,
    requests: set?.requests.map((r) => r.toJson()).toList() ?? const [],
    fullPage: o.flags.contains('full-page'),
    states: o.values.containsKey('state')
        ? _csv(o.values['state'])
        : set?.states ?? const [],
    themes:
        !o.values.containsKey('theme') && set != null && set.themes.isNotEmpty
            ? set.themes
            : theme == 'both'
                ? const ['light', 'dark']
                : [theme],
    // A store-only run renders just the store devices.
    devices: devices.isNotEmpty
        ? devices
        : store.isNotEmpty
            ? const []
            : set != null && set.devices.isNotEmpty
                ? set.devices
                : const ['phone'],
    locales: o.values.containsKey('locale')
        ? _csv(o.values['locale'])
        : set?.locales ?? const [],
    textScales: scales.isEmpty ? const [1.0] : scales,
    frame: o.flags.contains('frame'),
    statusBar: o.flags.contains('status-bar'),
    baseline: o.values['baseline'],
    threshold: threshold,
    changedFiles: changedFiles,
    store: store,
    captionPosition: position,
    storeBackground:
        background.isEmpty ? const ['#101418', '#26323F'] : background,
    network: o.flags.contains('network'),
    images: images,
    imageCache:
        o.values['image-cache'] ?? '.dart_tool/screen_catalog/http_cache',
    listOnly: o.flags.contains('list'),
    stubPlugins: !o.flags.contains('no-stub-plugins'),
    gitSha: gitSha,
    flutterVersion: flutterVersion,
    packageName: packageName,
    catalogPath: o.values['catalog'] ?? 'test/screen_catalog.dart',
    target: o.values['target'] ?? '',
    dartDefines: o.repeated['dart-define'] ?? const [],
  );
}

/// Failures reported by `flutter test --reporter json`, by test name.
Map<String, String> parseTestFailures(String jsonLines) {
  final names = <int, String>{};
  final errors = <int, String>{};
  final failed = <String, String>{};
  for (final line in const LineSplitter().convert(jsonLines)) {
    if (!line.startsWith('{')) continue;
    final Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      continue;
    }
    if (decoded is! Map) continue;
    final Map<Object?, Object?> event = decoded;
    final type = event['type'];
    if (type == 'testStart') {
      final test = event['test'] as Map;
      names[test['id'] as int] = '${test['name']}';
    } else if (type == 'error') {
      errors.putIfAbsent(event['testID'] as int, () => '${event['error']}');
    } else if (type == 'testDone' && event['result'] != 'success') {
      final id = event['testID'] as int;
      failed[names[id] ?? 'test $id'] = errors[id] ?? 'failed';
    }
  }
  return failed;
}

/// Adds what the test runner saw to the manifest: frames that never produced
/// a result become errors, and failures after a picture was written become
/// warnings.
void mergeTestFailures(
    Map<String, Object?> manifest, Map<String, String> failed) {
  final frames = (manifest['frames'] as List).cast<Map<String, Object?>>();
  final byId = {for (final f in frames) '${f['id']}': f};
  var errors = 0;
  failed.forEach((name, message) {
    final first = message.trim().split('\n').first;
    if (name.startsWith('render ')) {
      final id = name.substring('render '.length);
      final frame = byId[id];
      if (frame == null) {
        final parts = id.split('__');
        frames.add({
          'id': id,
          'screen': parts.first,
          'state': parts.length > 1 ? parts[1] : '',
          'theme': parts.length > 2 ? parts[2] : '',
          'device': parts.length > 3 ? parts[3] : '',
          'locale': '',
          'text_scale': 1.0,
          'status': 'error',
          'file': '',
          'pixels': '',
          'ms': 0,
          'errors': ['did not finish: $first'],
          'warnings': <String>[],
        });
      } else {
        // The test binding's own complaint about a handler adds nothing to
        // an error the frame already carries.
        if (!first.contains('overrode FlutterError.onError')) {
          (frame['warnings'] as List).add('after capture: $first');
        }
      }
    } else if (!name.startsWith('screen_catalog:')) {
      (manifest['problems'] as List).add('$name: $first');
    }
  });
  for (final f in frames) {
    if (f['status'] == 'error') errors++;
  }
  final totals = (manifest['totals'] as Map).cast<String, Object?>();
  totals['errors'] = errors;
  totals['warnings'] =
      frames.where((f) => (f['warnings'] as List).isNotEmpty).length;
  manifest['totals'] = totals;
}

/// Picks the exit code for a finished run.
int exitCodeFor(Map<String, Object?> manifest, {required bool failOnDiff}) {
  final problems = (manifest['problems'] as List? ?? const []);
  if (problems.isNotEmpty) return ExitCodes.noScreens;
  final totals = (manifest['totals'] as Map).cast<String, Object?>();
  final config = (manifest['config'] as Map).cast<String, Object?>();
  final planned = totals['planned'] as int? ?? 0;
  if (config['list_only'] == true) return ExitCodes.ok;
  if (planned == 0) {
    return config['changed_files'] == null ? ExitCodes.noScreens : ExitCodes.ok;
  }
  if ((totals['errors'] as int? ?? 0) > 0) return ExitCodes.frameErrors;
  if (failOnDiff && (totals['changed'] as int? ?? 0) > 0) {
    return ExitCodes.differs;
  }
  return ExitCodes.ok;
}

String _run(String exe, List<String> args, {String? cwd}) {
  try {
    final r =
        Process.runSync(exe, args, workingDirectory: cwd, runInShell: false);
    return r.exitCode == 0 ? '${r.stdout}'.trim() : '';
  } on ProcessException {
    return '';
  }
}

String _findFlutter(String? given) {
  if (given != null && given.isNotEmpty) return given;
  final env = Platform.environment;
  final bin = env['FLUTTER_BIN'];
  if (bin != null && bin.isNotEmpty) return bin;
  final root = env['FLUTTER_ROOT'];
  if (root != null && root.isNotEmpty) {
    final candidate = '$root/bin/flutter${Platform.isWindows ? '.bat' : ''}';
    if (File(candidate).existsSync()) return candidate;
  }
  // `dart run` inside a Flutter SDK: the dart binary sits in
  // <flutter>/bin/cache/dart-sdk/bin.
  final dart = File(Platform.resolvedExecutable);
  final guess = '${dart.parent.parent.parent.parent.path}/flutter'
      '${Platform.isWindows ? '.bat' : ''}';
  if (File(guess).existsSync()) return guess;
  return 'flutter';
}

List<String> _changedFiles(String root, String? base) {
  final out = <String>{};
  void add(List<String> args) {
    final result = Process.runSync('git', args, workingDirectory: root);
    if (result.exitCode != 0) {
      throw const FormatException(
          'Git change detection failed; verify repository and base history');
    }
    out.addAll(
        (result.stdout as String).split('\x00').where((s) => s.isNotEmpty));
  }

  if (base != null && base.isNotEmpty) {
    add(['diff', '--name-only', '-z', '--relative', '$base...HEAD', '--']);
  }
  add(['diff', '--name-only', '-z', '--relative', 'HEAD', '--']);
  add(['ls-files', '-z', '--others', '--exclude-standard']);
  return out.toList()..sort();
}

/// Runs the command in [root] and returns the exit code.
Future<int> runCli(
  List<String> args, {
  String? root,
  StringSink? out,
  StringSink? err,
}) async {
  final cliStartMs = DateTime.now().millisecondsSinceEpoch;
  final stdoutSink = out ?? stdout;
  final stderrSink = err ?? stderr;
  final dir = root ?? Directory.current.path;
  final CliOptions o;
  try {
    o = parseArgs(args);
  } on FormatException catch (e) {
    if (args.contains('--json')) {
      stdoutSink.writeln(jsonEncode(
          {'ok': false, 'exit_code': ExitCodes.usage, 'error': e.message}));
      return ExitCodes.usage;
    }
    stderrSink
      ..writeln('screen_catalog: ${e.message}')
      ..writeln('Run with --help for the options.');
    return ExitCodes.usage;
  }
  final json = o.flags.contains('json');
  void say(String line) {
    if (!json) stdoutSink.writeln(line);
  }

  int fail(int code, String message, {String hint = ''}) {
    if (json) {
      stdoutSink.writeln(jsonEncode({
        'ok': false,
        'exit_code': code,
        'error': message,
        if (hint.isNotEmpty) 'hint': hint,
      }));
    } else {
      stderrSink.writeln('screen_catalog: $message');
      if (hint.isNotEmpty) stderrSink.writeln(hint);
    }
    return code;
  }

  if (o.flags.contains('help')) {
    stdoutSink.write(_usage);
    return ExitCodes.ok;
  }
  if (o.flags.contains('version')) {
    stdoutSink.writeln('screen_catalog $kToolVersion');
    return ExitCodes.ok;
  }
  if (o.flags.contains('stores')) {
    for (final t in StoreTarget.all) {
      stdoutSink.writeln(
          '${t.id.padRight(16)} ${t.required ? 'required' : 'optional'}'
          '  ${t.label}  ->  ${t.folder}');
    }
    return ExitCodes.ok;
  }
  if (o.flags.contains('devices')) {
    stdoutSink.writeln(
      'phone 402x874@3 | phone-large 440x956@3 | phone-small 375x667@2 | '
      'tablet 1032x1376@2 | android 412x915@2.625 | android-compact 360x640@3 | '
      'android-tablet 720x1280@2 | android-tablet-10 1080x1920@2\n'
      'Add your own with `devices:` in the catalog.',
    );
    return ExitCodes.ok;
  }

  final pubspec = File('$dir/pubspec.yaml');
  if (!pubspec.existsSync()) {
    return fail(ExitCodes.usage, 'no pubspec.yaml in $dir',
        hint: 'Run this from the root of a Flutter app.');
  }
  final packageName = readPackageName(pubspec.readAsStringSync());
  final RunConfig probe;
  try {
    if (o.values['set'] != null) {
      final path = o.values['set']!;
      final file = File(resolveInputPath(dir, path));
      if (!file.existsSync()) {
        throw FormatException('set file does not exist: $path');
      }
      o.screenSet = ScreenSet.parse(file.readAsStringSync(), path: path);
      if (o.screenSet!.changedSince != null) {
        o.flags.add('changed');
        o.values.putIfAbsent('base', () => o.screenSet!.changedSince!);
      }
    }
    probe = configFrom(o);
  } on FormatException catch (e) {
    return fail(ExitCodes.usage, e.message);
  }

  final catalog = File('$dir/${probe.catalogPath}');
  if (!catalog.existsSync()) {
    final target = probe.target;
    if (target.isNotEmpty && !File('$dir/$target').existsSync()) {
      return fail(ExitCodes.usage, '--target $target does not exist');
    }
    final found = discover(dir, entry: target);
    catalog
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(scaffoldCatalog(found));
    say('screen_catalog: wrote ${probe.catalogPath}');
    if (found.routeSources.isNotEmpty) {
      say('  routes found in: ${found.routeSources.join(', ')}');
    }
    for (final note in found.notes) {
      say('  note: $note');
    }
    if (found.parameterised.isNotEmpty) {
      say('  ${found.parameterised.length} route(s) with parameters are listed '
          'as comments; fill in real values to render them');
    }
    if (found.appExpression.isEmpty) {
      return fail(
        ExitCodes.noScreens,
        target.isEmpty
            ? 'no screens discovered: there is no runApp(...) under lib/'
            : 'no screens discovered: there is no runApp(...) in $target',
        hint: 'Open ${probe.catalogPath}, list your screens with '
            'Screen.widget(...), then run again.',
      );
    }
    say('  ${found.routes.length} screen(s): ${found.routes.join(' ')}');
    if (found.localNames.isNotEmpty && !o.flags.contains('init')) {
      return fail(
        ExitCodes.noScreens,
        'the starter catalog needs one edit before it can render',
        hint: 'Open ${probe.catalogPath}: `app:` uses '
            '${found.localNames.join(', ')}, which only exist(s) inside main(). '
            'Replace with fakes, then run again.',
      );
    }
  } else if (o.flags.contains('init')) {
    say('screen_catalog: ${probe.catalogPath} already exists, left as it is');
  }
  if (o.flags.contains('init')) return ExitCodes.ok;

  final flutter = _findFlutter(o.values['flutter']);
  final versionJson = _run(flutter, ['--version', '--machine']);
  var flutterVersion = '';
  try {
    flutterVersion =
        '${(jsonDecode(versionJson) as Map)['frameworkVersion'] ?? ''}';
  } on Object {
    flutterVersion = '';
  }
  if (versionJson.isEmpty) {
    return fail(ExitCodes.toolFailure, 'could not run "$flutter"',
        hint: 'Put flutter on PATH, set FLUTTER_ROOT or pass --flutter PATH.');
  }
  try {
    final config = configFrom(
      o,
      gitSha: _run('git', ['rev-parse', '--short', 'HEAD'], cwd: dir),
      flutterVersion: flutterVersion,
      packageName: packageName,
      changedFiles: o.flags.contains('changed')
          ? _changedFiles(dir, o.values['base'])
          : null,
    );
    final outDir = Directory(absolutePath(dir, config.out));
    if (config.baseline != null &&
        pathsOverlap(outDir.path, absolutePath(dir, config.baseline!))) {
      return fail(
          ExitCodes.usage, 'baseline and output directories must not overlap');
    }
    prepareOutput(outDir.path);
    // Serialize CLI runs per application, including runs targeting different outputs.
    final lock = File('$dir/.screen_catalog.lock');
    try {
      lock.createSync(exclusive: true);
    } on FileSystemException {
      return fail(ExitCodes.toolFailure,
          'another catalog run holds .screen_catalog.lock; remove a stale lock only after checking the process');
    }
    final outputLock = File('${outDir.path}/.screen_catalog.lock');
    try {
      outputLock.createSync(exclusive: true);
    } on FileSystemException {
      lock.deleteSync();
      return fail(ExitCodes.toolFailure,
          'another catalog run owns this output directory');
    }
    final privateDir =
        Directory.systemTemp.createTempSync('screen_catalog_config_');
    try {
      for (final name in ['index.html', 'contact_sheet.png', 'overview.png']) {
        final stale = File('${outDir.path}/$name');
        if (stale.existsSync()) stale.deleteSync();
      }
      final manifestFile = File('${outDir.path}/manifest.json');
      final previousFile = File('${outDir.path}/manifest.previous.json');
      if (previousFile.existsSync()) previousFile.deleteSync();
      if (config.incremental && manifestFile.existsSync()) {
        manifestFile.copySync(previousFile.path);
      }
      if (manifestFile.existsSync()) manifestFile.deleteSync();
      final configFile = File('${privateDir.path}/config.json');

      say('screen_catalog: rendering with flutter test (the first compile takes a while)');
      final watch = Stopwatch()..start();
      configFile.writeAsStringSync(jsonEncode({
        ...config.toJson(),
        'out': outDir.path,
        'cli_start_ms': cliStartMs,
        'spawn_ms': DateTime.now().millisecondsSinceEpoch
      }));
      var jobs = resolveJobs(config.jobs,
          frames: 0, cores: Platform.numberOfProcessors);
      if (config.jobs == 'auto' && !config.listOnly) {
        configFile.writeAsStringSync(jsonEncode(
            {...config.toJson(), 'out': outDir.path, 'list_only': true}));
        final probeResult = await Process.run(
            flutter,
            [
              'test',
              '--no-pub',
              config.catalogPath,
              '--reporter',
              'json',
              for (final define in config.dartDefines) '--dart-define=$define',
              for (final file
                  in o.repeated['dart-define-from-file'] ?? const <String>[])
                '--dart-define-from-file=$file',
            ],
            workingDirectory: dir,
            environment: {kConfigEnv: configFile.path});
        if (probeResult.exitCode != 0 || !manifestFile.existsSync()) {
          return fail(ExitCodes.toolFailure, 'could not plan automatic shards',
              hint: '${probeResult.stderr}');
        }
        final planned = jsonDecode(manifestFile.readAsStringSync()) as Map;
        jobs = resolveJobs('auto',
            frames: (planned['totals'] as Map)['planned'] as int,
            cores: Platform.numberOfProcessors);
        manifestFile.deleteSync();
      }
      if (config.listOnly) jobs = 1;
      for (final f in outDir.listSync().whereType<File>()) {
        if (RegExp(r'^(manifest\.shard-\d+\.json|shard-\d+\.done)$')
            .hasMatch(f.uri.pathSegments.last)) {
          f.deleteSync();
        }
      }
      configFile.writeAsStringSync(jsonEncode({
        ...config.toJson(),
        'jobs': '$jobs',
        'external_inputs': fnv64(utf8.encode(jsonEncode([
          for (final path
              in o.repeated['dart-define-from-file'] ?? const <String>[])
            File(resolveInputPath(dir, path)).readAsStringSync()
        ]))),
        'out': outDir.path,
        'cli_start_ms': cliStartMs,
        'spawn_ms': DateTime.now().millisecondsSinceEpoch,
      }));
      final entries = <File>[];
      final log = StringBuffer();
      final errLog = StringBuffer();
      int testExit;
      try {
        cleanupStaleShardEntries(dir);
        if (!config.listOnly) {
          for (var i = 0; i < jobs; i++) {
            final entry = File('$dir/test/.screen_catalog_shard_$i.dart');
            entry.parent.createSync(recursive: true);
            entry.writeAsStringSync(
                "import 'dart:async';\nimport '${catalog.absolute.uri}' as c;\nvoid main() => runZoned(c.main, zoneValues: {#screenCatalogShard: $i, #screenCatalogShards: $jobs});\n");
            entries.add(entry);
          }
        }
        final process = await Process.start(
            flutter,
            [
              'test',
              '--no-pub',
              if (config.listOnly) config.catalogPath,
              for (final entry in entries) entry.path,
              '--reporter',
              'json',
              '-j',
              '$jobs',
              for (final define in config.dartDefines) '--dart-define=$define',
              for (final file
                  in o.repeated['dart-define-from-file'] ?? const <String>[])
                '--dart-define-from-file=$file',
            ],
            workingDirectory: dir,
            environment: {kConfigEnv: configFile.path},
            runInShell: false);
        final done = Future.wait([
          process.stdout.transform(utf8.decoder).forEach(log.write),
          process.stderr.transform(utf8.decoder).forEach(errLog.write),
        ]);
        testExit = await process.exitCode;
        await done;
      } finally {
        for (final entry in entries) {
          if (entry.existsSync()) entry.deleteSync();
        }
      }
      watch.stop();
      File('${outDir.path}/flutter_test.log')
          .writeAsStringSync('$log\n--- stderr ---\n$errLog');
      final failures = parseTestFailures('$log');

      if (!manifestFile.existsSync()) {
        final loading = failures.entries
            .map((e) => '${e.key}: ${e.value}')
            .join('\n')
            .split('\n')
            .take(30)
            .join('\n');
        return fail(
          ExitCodes.toolFailure,
          'flutter test could not run ${config.catalogPath} (exit $testExit)',
          hint: '${loading.isEmpty ? '$errLog'.trim() : loading}\n'
              'Full log: ${outDir.path}/flutter_test.log',
        );
      }
      final manifest = (jsonDecode(manifestFile.readAsStringSync()) as Map)
          .cast<String, Object?>();
      mergeTestFailures(manifest, failures);
      (manifest['totals'] as Map)['wall_ms'] = watch.elapsedMilliseconds;
      (manifest['timing'] as Map)['wall_ms'] =
          DateTime.now().millisecondsSinceEpoch - cliStartMs;
      manifestFile.writeAsStringSync(
          const JsonEncoder.withIndent(' ').convert(manifest));
      var frames = (manifest['frames'] as List).cast<Map<String, Object?>>();
      final totals = (manifest['totals'] as Map).cast<String, Object?>();
      var code =
          exitCodeFor(manifest, failOnDiff: o.flags.contains('fail-on-diff'));

      if (testExit != 0 && code == ExitCodes.ok) code = ExitCodes.toolFailure;
      if (!config.listOnly &&
          ((totals['planned'] as int) != frames.length ||
              frames.any((f) => (f['file'] ?? '') == ''))) {
        code = ExitCodes.toolFailure;
      }

      if (config.listOnly) {
        final screens =
            (manifest['screens'] as List).cast<Map<String, Object?>>();
        if (json) {
          stdoutSink.writeln(jsonEncode({
            'ok': code == ExitCodes.ok,
            'exit_code': code,
            'screens': screens,
            'states': manifest['states'],
          }));
        } else {
          for (final s in screens) {
            final id = '${s['id']}'.padRight(24);
            stdoutSink.writeln('$id${s['location'] ?? '(widget)'}');
          }
          stdoutSink
              .writeln('states: ${(manifest['states'] as List).join(', ')}');
        }
        return code;
      }

      if (o.flags.contains('update-baseline') && config.baseline != null) {
        final base = Directory(absolutePath(dir, config.baseline!))
          ..createSync(recursive: true);
        var copied = 0;
        for (final f in frames) {
          if ('${f['file']}'.isEmpty || f['status'] == 'error') continue;
          File('${outDir.path}/${f['file']}')
              .copySync('${base.path}/${f['id']}.png');
          copied++;
        }
        say('screen_catalog: baseline updated, $copied frame(s) in ${base.path}');
      }
      var galleryManifest = manifest;
      if (config.baseline != null && '${config.baseline}'.isNotEmpty) {
        galleryManifest = attachBaselineSnapshots(
          manifest: manifest,
          baselineRoot: absolutePath(dir, config.baseline!),
          outRoot: outDir.path,
        );
        manifestFile.writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert(galleryManifest),
        );
        frames =
            (galleryManifest['frames'] as List).cast<Map<String, Object?>>();
      }
      if (frames.isNotEmpty) {
        File('${outDir.path}/index.html')
            .writeAsStringSync(buildGallery(galleryManifest));
      }

      final problems = (manifest['problems'] as List).cast<Object?>();
      final sheetRaw = (manifest['contact_sheet'] ?? '').toString();
      final sheet = sheetRaw.isEmpty ? '' : '${outDir.path}/$sheetRaw';
      if (json) {
        stdoutSink.writeln(jsonEncode({
          'ok': code == ExitCodes.ok,
          'exit_code': code,
          'out': outDir.path,
          'manifest': manifestFile.path,
          'gallery': frames.isEmpty ? '' : '${outDir.path}/index.html',
          'contact_sheet': sheet,
          'overview': (manifest['overview'] ?? '') == ''
              ? ''
              : '${outDir.path}/${manifest['overview']}',
          'seconds': watch.elapsedMilliseconds / 1000,
          'totals': totals,
          'timing': manifest['timing'],
          'problems': problems,
          'unchanged_screens': manifest['unchanged_screens'],
          'frames': [
            for (final f in frames) jsonFrameForCli(f, outDir.path),
          ],
        }));
        return code;
      }

      if (problems.isNotEmpty) {
        stderrSink.writeln('screen_catalog: cannot run:');
        for (final p in problems) {
          stderrSink.writeln('  $p');
        }
        return code;
      }
      final planned = totals['planned'] as int? ?? 0;
      if (planned == 0) {
        if (config.changedFiles != null) {
          say('screen_catalog: no screen is affected by the changed files '
              '(${config.changedFiles!.length} changed)');
        } else {
          stderrSink.writeln('screen_catalog: nothing to render');
        }
        return code;
      }
      final seconds = (watch.elapsedMilliseconds / 1000).toStringAsFixed(1);
      say('screen_catalog: ${totals['rendered']} of $planned frame(s) in $seconds s'
          ', ${totals['reused'] ?? 0} reused, ${totals['errors']} with errors, ${totals['warnings']} with warnings'
          '${totals['changed'] == null ? '' : ', ${totals['changed']} changed'}');
      final timing = manifest['timing'] as Map;
      say('  timing    tool ${timing['tool_ms']} ms, boot ${timing['boot_ms']} ms, '
          'frames ${timing['frames_ms']} ms, sheet ${timing['sheet_ms']} ms, '
          'wall ${timing['wall_ms']} ms');
      final skipped = (manifest['unchanged_screens'] as List? ?? const []);
      if (skipped.isNotEmpty) {
        say('  skipped as unchanged: ${skipped.join(', ')}');
      }
      for (final f in frames) {
        for (final e in (f['errors'] as List)) {
          say('  error    ${f['id']}: $e');
        }
      }
      for (final f in frames) {
        for (final w in (f['warnings'] as List)) {
          say('  warning  ${f['id']}: $w');
        }
      }
      say('  frames    ${outDir.path}/frames/');
      if (sheet.isNotEmpty) say('  sheet     $sheet');
      if ((manifest['overview'] ?? '') != '') {
        say('  overview  ${outDir.path}/${manifest['overview']}');
      }
      say('  gallery   ${outDir.path}/index.html');
      say('  manifest  ${manifestFile.path}');
      if (config.store.isNotEmpty) say('  store     ${outDir.path}/store/');
      return code;
    } finally {
      privateDir.deleteSync(recursive: true);
      outputLock.deleteSync();
      lock.deleteSync();
    }
  } on FormatException catch (e) {
    return fail(ExitCodes.usage, e.message);
  } on FileSystemException catch (e) {
    return fail(ExitCodes.toolFailure, e.message);
  } on ProcessException catch (e) {
    return fail(ExitCodes.toolFailure, e.message);
  }
}
