/// Turns a catalog into tests, one per frame, and writes the run's outputs.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'changed.dart';
import 'output_safety.dart';
import 'compose.dart';
import 'config.dart';
import 'model.dart';
import 'render.dart';
import 'stores.dart';
import 'select.dart';
import 'steps.dart';
import 'overview.dart';
import 'timing.dart';
import 'shard.dart';
import 'incremental.dart';

/// The frames a run will render, and why others were left out.
class FramePlan {
  /// Frames in render order.
  final List<FrameSpec> frames = [];

  /// Reasons the plan is unusable. Not empty means nothing is rendered.
  final List<String> problems = [];

  /// Screens left out by `--changed`.
  final List<String> unchanged = [];

  /// Store targets per frame id.
  final Map<String, List<StoreTarget>> storeTargets = {};
}

final RegExp _idPattern = RegExp(r'^[a-z0-9][a-z0-9_-]*$');

/// Expands [catalog] under [config] into frames. Never throws: problems are
/// returned on the plan so the run can fail closed with a clear message.
FramePlan planFrames(ScreenCatalog catalog, RunConfig config,
    {String root = '.'}) {
  final plan = FramePlan();
  if (catalog.screens.isEmpty) {
    plan.problems.add('the catalog has no screens');
    return plan;
  }
  for (final state in catalog.states) {
    if (!_idPattern.hasMatch(state.id)) plan.problems.add('invalid state id');
  }
  for (final device in [...catalog.devices, ...Device.builtIn]) {
    if (!_idPattern.hasMatch(device.id)) plan.problems.add('invalid device id');
    if (!device.width.isFinite ||
        !device.height.isFinite ||
        !device.pixelRatio.isFinite ||
        device.width <= 0 ||
        device.height <= 0 ||
        device.pixelRatio <= 0 ||
        device.width * device.height * device.pixelRatio * device.pixelRatio >
            40000000) {
      plan.problems.add('device dimensions exceed the 40 megapixel bound');
    }
  }
  for (final locale in config.locales) {
    if (!RegExp(r'^[A-Za-z]{2,8}(?:[-_][A-Za-z0-9]{1,8})*$').hasMatch(locale)) {
      plan.problems.add('invalid locale tag');
    }
  }
  if (config.textScales.any((s) => !s.isFinite || s <= 0 || s > 10)) {
    plan.problems.add('text scale must be finite and in (0, 10]');
  }
  if (!config.fullPageMax.isFinite ||
      config.fullPageMax <= 0 ||
      config.fullPageMax > 20000) {
    plan.problems.add('full page height must be in (0, 20000]');
  }
  final ids = <String>{};
  for (final s in catalog.screens) {
    if (!_idPattern.hasMatch(s.id)) {
      plan.problems.add('screen id "${s.id}" must match ${_idPattern.pattern}');
    }
    if (!ids.add(s.id)) plan.problems.add('screen id "${s.id}" is used twice');
    if (s.location != null && catalog.app == null) {
      plan.problems.add(
        'screen "${s.id}" is a route but the catalog has no `app:` builder',
      );
    }
  }
  var screens = catalog.screens;
  if (config.screens.isNotEmpty) {
    for (final want in config.screens) {
      if (!catalog.screens.any((s) =>
          matchesSelector(want, id: s.id, section: s.section, tags: s.tags))) {
        plan.problems.add(
          'unknown screen "$want"; known: ${ids.join(', ')}',
        );
      }
    }
    screens = [
      for (final s in screens)
        if (config.screens.any((want) =>
            matchesSelector(want, id: s.id, section: s.section, tags: s.tags)))
          s,
    ];
  }
  if (config.requests.isNotEmpty && config.screens.isEmpty) screens = [];
  final requestFrames = <FrameSpec>[];
  for (final raw in config.requests) {
    try {
      final request = ScreenRequest.fromJson(raw);
      if (!_idPattern.hasMatch(request.id) || !ids.add(request.id)) {
        plan.problems.add(
            'request id "${request.id}" must be unique and match ${_idPattern.pattern}');
        continue;
      }
      final base = catalog.screens.where((s) => s.id == request.screen);
      if (base.isEmpty) {
        plan.problems
            .add('request "${request.id}": unknown screen "${request.screen}"');
        continue;
      }
      final synthetic = base.first.copyWith(
          id: request.id, steps: [...base.first.steps, ...request.steps]);
      final sub = planFrames(
          ScreenCatalog(
              screens: [synthetic],
              app: catalog.app,
              states: catalog.states,
              devices: catalog.devices),
          RunConfig.fromJson({
            ...config.toJson(),
            'requests': <Object?>[],
            'screens': [request.id],
            if (request.theme != null) 'themes': [request.theme],
            if (request.state != null) 'states': [request.state],
            if (request.device != null) 'devices': [request.device],
            if (request.locale != null) 'locales': [request.locale],
          }),
          root: root);
      plan.problems
          .addAll(sub.problems.map((p) => 'request "${request.id}": $p'));
      plan.unchanged.addAll(sub.unchanged);
      plan.storeTargets.addAll(sub.storeTargets);
      requestFrames.addAll(sub.frames.map((f) => FrameSpec(
          screen: f.screen,
          state: f.state,
          dark: f.dark,
          device: f.device,
          locale: f.locale,
          textScale: f.textScale,
          storeTarget: f.storeTarget,
          request: request)));
    } on FormatException catch (e) {
      plan.problems.add(e.message);
    }
  }
  final states = <ScreenState>[];
  if (catalog.states.isEmpty) {
    states.add(ScreenState.base);
  } else if (config.states.isEmpty) {
    states.add(catalog.states.first);
  } else if (config.states.contains('all')) {
    states.addAll(catalog.states);
  } else {
    for (final want in config.states) {
      final hit = catalog.states.where((s) => s.id == want);
      if (hit.isEmpty) {
        plan.problems.add(
          'unknown state "$want"; known: '
          '${catalog.states.map((s) => s.id).join(', ')}',
        );
      } else {
        states.add(hit.first);
      }
    }
  }
  final themes = <bool>[];
  for (final t in config.themes) {
    if (t == 'light') {
      themes.add(false);
    } else if (t == 'dark') {
      themes.add(true);
    } else {
      plan.problems.add('unknown theme "$t"; known: light, dark');
    }
  }
  final devices = <Device>[];
  for (final id in config.devices) {
    final d = catalog.device(id);
    if (d == null) {
      plan.problems.add(
        'unknown device "$id"; known: '
        '${[
          ...catalog.devices,
          ...Device.builtIn
        ].map((d) => d.id).toSet().join(', ')}',
      );
    } else {
      devices.add(d);
    }
  }
  var targets = const <StoreTarget>[];
  try {
    targets = StoreTarget.resolve(config.store);
  } on ArgumentError catch (e) {
    plan.problems.add('${e.message}');
  }
  if (plan.problems.isNotEmpty) return plan;

  final changed = config.changedFiles;
  if (changed != null &&
      !changeTouchesEverything(changed, config.catalogPath)) {
    final kept = <Screen>[];
    for (final s in screens) {
      final affected = screenIsAffected(
        root: root,
        sources: s.sources,
        changed: changed,
        packageName: config.packageName,
      );
      if (affected) {
        kept.add(s);
      } else {
        plan.unchanged.add(s.id);
      }
    }
    screens = kept;
  }

  final locales = config.locales.isEmpty ? const [''] : config.locales;
  final seen = <String>{};
  void add(FrameSpec spec, [StoreTarget? target]) {
    if (seen.add(spec.id)) plan.frames.add(spec);
    if (target != null) {
      plan.storeTargets.putIfAbsent(spec.id, () => []).add(target);
    }
  }

  for (final screen in screens) {
    for (final state in states) {
      for (final device in devices) {
        for (final locale in locales) {
          for (final scale in config.textScales) {
            for (final dark in themes) {
              add(FrameSpec(
                screen: screen,
                state: state,
                dark: dark,
                device: device,
                locale: locale,
                textScale: scale,
              ));
            }
          }
        }
      }
    }
    // Store images: default state, first theme, scale 1, every locale.
    for (final target in targets) {
      for (final locale
          in config.locales.isEmpty ? const ['en-US'] : config.locales) {
        add(
          FrameSpec(
            screen: screen,
            state: states.first,
            dark: themes.isNotEmpty && themes.first,
            device: catalog.device(target.device)!,
            locale: locale,
            textScale: 1,
          ),
          target,
        );
      }
    }
  }
  plan.frames.addAll(requestFrames);
  if (plan.frames.length > 1000) {
    plan.problems.add('at most 1000 frames per run');
  }
  return plan;
}

/// Builds the manifest for a run.
Map<String, Object?> buildManifest({
  required RunConfig config,
  required FramePlan plan,
  required List<FrameResult> results,
  required RenderSession? session,
  required ScreenCatalog catalog,
  required int wallMilliseconds,
  String contactSheet = '',
  String overview = '',
  int? firstFrameMs,
  int sheetMilliseconds = 0,
}) {
  final errors = results.where((r) => r.status == 'error').length;
  final changed = results
      .where((r) => (r.diffRatio ?? 0) > config.threshold || r.baselineMissing)
      .length;
  return {
    'timing': buildTiming(config,
        firstFrameMs: firstFrameMs,
        frameMs: results.where((r) => !r.reused).map((r) => r.milliseconds),
        sheetMs: sheetMilliseconds,
        nowMs: DateTime.now().millisecondsSinceEpoch,
        fallbackWallMs: wallMilliseconds),
    'schema': 1,
    'tool': 'screen_catalog',
    'version': kToolVersion,
    'generated_at': DateTime.now().toUtc().toIso8601String(),
    'git_sha': config.gitSha,
    'flutter': config.flutterVersion,
    'host': '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    'renderer': 'flutter_tester (flutter test, software rasteriser)',
    'config': config.toJson()
      ..['dart_defines'] = [
        for (final d in config.dartDefines) '${d.split('=').first}=<redacted>'
      ],
    'problems': plan.problems,
    'screens': [
      for (final s in catalog.screens)
        {
          'id': s.id,
          'section': s.section,
          'tags': s.tags,
          'kind': s.location != null ? 'route' : 'widget',
          if (s.location != null) 'location': s.location,
        },
    ],
    'states': [for (final s in catalog.states) s.id],
    'unchanged_screens': plan.unchanged,
    'totals': {
      'planned': plan.frames.length,
      'rendered': results.where((r) => r.file.isNotEmpty && !r.reused).length,
      'reused': results.where((r) => r.reused).length,
      'errors': errors,
      'warnings': results.where((r) => r.warnings.isNotEmpty).length,
      'changed': config.baseline == null ? null : changed,
      'ms': wallMilliseconds,
    },
    'fonts': session?.fonts?.toJson(),
    'warnings': session?.mediaWarnings.toList() ?? const <String>[],
    'stubbed_channels': session?.stubbedChannels.toList() ?? const <String>[],
    'contact_sheet': contactSheet,
    'overview': overview,
    'sheet_cells': contactSheet.isEmpty
        ? 0
        : results.where((r) => r.file.isNotEmpty).length,
    'frames': [for (final r in results) r.toJson()],
  };
}

void _write(RunConfig config, Map<String, Object?> manifest, {int? shard}) {
  File(
      '${config.out}/${shard == null ? 'manifest' : 'manifest.shard-$shard'}.json')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(const JsonEncoder.withIndent(' ').convert(manifest));
}

/// Declares one test per frame of [catalog]. Call it from `main()` of the
/// catalog file:
///
/// ```dart
/// void main() => runScreenCatalog(catalog);
/// ```
///
/// Options come from the file named by the `SCREEN_CATALOG_CONFIG`
/// environment variable (the command line tool writes it), or from [config].
void runScreenCatalog(ScreenCatalog catalog, {RunConfig? config}) {
  final cfg = config ?? RunConfig.fromEnvironment();
  prepareOutput(cfg.out);
  if (!Platform.environment.containsKey(kConfigEnv)) {
    final lock = File('${cfg.out}/.screen_catalog.lock');
    lock.createSync(exclusive: true);
    tearDownAll(() => lock.deleteSync());
  }
  final plan = planFrames(catalog, cfg);
  final shard = Zone.current[#screenCatalogShard] as int?;
  final jobs = Zone.current[#screenCatalogShards] as int? ?? 1;
  final assigned = planShard(plan.frames, shard ?? 0, jobs);
  final results = <FrameResult>[];
  final digests = <String, String>{};
  final cached = <String, Map<String, Object?>>{};
  if (cfg.incremental &&
      cfg.baseline == null &&
      !cfg.network &&
      cfg.images != 'fetch' &&
      cfg.requests.isEmpty &&
      !cfg.fullPage &&
      catalog.screens.every((s) => s.steps.isEmpty)) {
    final previous = readPrevious(
        '${cfg.out}/${shard == null ? 'manifest.json' : 'manifest.previous.json'}');
    for (final raw in previous['frames'] as List? ?? []) {
      if (raw is Map && raw['id'] is String) {
        cached[raw['id'] as String] = raw.cast<String, Object?>();
      }
    }
    for (final spec in plan.frames) {
      digests.putIfAbsent(
          spec.screen.id,
          () => screenDigest(
              root: Directory.current.path,
              sources: spec.screen.sources,
              config: cfg));
    }
  }
  final reusable = <String>{};
  for (final id in digests.keys) {
    final frames = plan.frames.where((spec) => spec.screen.id == id);
    if (frames.every((spec) =>
        cached.containsKey(spec.id) &&
        reusableFrame(cached[spec.id]!, digests[id]!, cfg.out))) {
      reusable.add(id);
    }
  }

  final session = RenderSession(catalog, cfg);
  tearDownAll(session.pluginChannels.dispose);
  final watch = Stopwatch()..start();
  int? firstFrameMs;
  var sheetMilliseconds = 0;
  session.storeTargets.addAll(plan.storeTargets);
  // Store files are numbered in catalog order among the screens rendered.
  for (final spec in plan.frames) {
    session.screenOrder
        .putIfAbsent(spec.screen.id, () => session.screenOrder.length);
  }

  Map<String, Object?> manifest({String sheet = '', String overview = ''}) =>
      buildManifest(
        config: cfg,
        plan: plan,
        results: results,
        session: session,
        catalog: catalog,
        wallMilliseconds: watch.elapsedMilliseconds,
        contactSheet: sheet,
        overview: overview,
        firstFrameMs: firstFrameMs,
        sheetMilliseconds: sheetMilliseconds,
      );

  if (plan.problems.isNotEmpty) {
    File('${cfg.out}/manifest.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(manifest()));
    test('screen_catalog: configuration', () {
      fail('screen_catalog cannot run:\n  ${plan.problems.join('\n  ')}');
    });
    return;
  }
  if (cfg.listOnly) {
    _write(cfg, manifest(), shard: shard);
    test('screen_catalog: list', () {});
    return;
  }
  if (plan.frames.isEmpty) {
    File('${cfg.out}/manifest.json')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(manifest()));
    test('screen_catalog: nothing to render', () {
      // Fail closed, unless --changed found that no screen is affected.
      if (cfg.changedFiles == null) {
        fail('screen_catalog planned zero frames');
      }
    });
    return;
  }

  for (final spec in assigned) {
    if (reusable.contains(spec.screen.id)) {
      results.add(FrameResult.fromJson(spec, cached[spec.id]!)..reused = true);
      continue;
    }
    testWidgets('render ${spec.id}', (tester) async {
      firstFrameMs ??= DateTime.now().millisecondsSinceEpoch;
      final result = await renderFrame(tester, session, spec);
      result.digest = digests[spec.screen.id] ?? '';
      results.add(result);
      _write(cfg, manifest(), shard: shard);
    });
  }

  if (shard != null) {
    test('screen_catalog: shard done', () {
      _write(cfg, manifest(), shard: shard);
      File('${cfg.out}/shard-$shard.done').writeAsStringSync('');
    });
    if (shard != 0) return;
  }

  testWidgets('screen_catalog: contact sheet', (tester) async {
    if (shard != null) {
      await tester.runAsync(() async {
        final deadline = DateTime.now().add(const Duration(minutes: 10));
        while (true) {
          final missing = [
            for (var i = 1; i < jobs; i++)
              if (!File('${cfg.out}/shard-$i.done').existsSync()) i
          ];
          if (missing.isEmpty) break;
          if (DateTime.now().isAfter(deadline)) {
            throw StateError('missing shards: ${missing.join(', ')}');
          }
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        final specs = {for (final spec in plan.frames) spec.id: spec};
        for (var i = 1; i < jobs; i++) {
          final other = jsonDecode(
                  File('${cfg.out}/manifest.shard-$i.json').readAsStringSync())
              as Map;
          session.stubbedChannels
              .addAll((other['stubbed_channels'] as List).cast<String>());
          session.mediaWarnings
              .addAll((other['warnings'] as List? ?? []).cast<String>());
          final boot = (other['timing'] as Map)['boot_ms'] as int;
          if (cfg.spawnMs != null && boot > 0) {
            final started = cfg.spawnMs! + boot;
            if (firstFrameMs == null || started < firstFrameMs!) {
              firstFrameMs = started;
            }
          }

          for (final raw in other['frames'] as List) {
            final j = (raw as Map).cast<String, Object?>();
            results.add(FrameResult.fromJson(specs[j['id']]!, j));
          }
        }
        final order = {
          for (var i = 0; i < plan.frames.length; i++) plan.frames[i].id: i
        };
        results.sort((a, b) => order[a.spec.id]!.compareTo(order[b.spec.id]!));
      });
    }

    final sheetWatch = Stopwatch()..start();
    _flagIdenticalThemes(results);
    var sheet = '';
    var overview = '';
    await tester.runAsync(() async {
      final cells = <SheetCell>[];
      for (final r in results) {
        if (r.file.isEmpty) continue;
        final path = r.framed.isNotEmpty ? r.framed : r.file;
        cells.add(SheetCell(
          png: File('${cfg.out}/$path').readAsBytesSync(),
          title: r.spec.screen.id,
          detail: [
            r.spec.state.id,
            r.spec.theme,
            r.spec.device.id,
            if (r.spec.locale.isNotEmpty) r.spec.locale,
            if (r.spec.textScale != 1.0) 'text x${r.spec.textScale}',
          ].join(' · '),
          error: r.status == 'error',
          changed: (r.diffRatio ?? 0) > cfg.threshold,
        ));
      }
      if (cells.isEmpty) return;
      final errors = results.where((r) => r.status == 'error').length;
      final png = await contactSheet(
        cells,
        heading: '${cfg.packageName.isEmpty ? 'Screens' : cfg.packageName}: '
            '${cells.length} frames'
            '${errors > 0 ? ', $errors with errors' : ''}',
        footer: 'screen_catalog $kToolVersion · flutter test'
            '${cfg.flutterVersion.isEmpty ? '' : ' · Flutter ${cfg.flutterVersion}'}'
            '${cfg.gitSha.isEmpty ? '' : ' · ${cfg.gitSha}'}'
            ' · not a device capture',
      );
      File('${cfg.out}/contact_sheet.png').writeAsBytesSync(png);
      sheet = 'contact_sheet.png';
      overview = await writeOverview(results, cfg.out);
    });
    sheetMilliseconds = sheetWatch.elapsedMilliseconds;
    final merged = manifest(sheet: sheet, overview: overview);
    (merged['timing'] as Map)['jobs'] = jobs;
    File('${cfg.out}/manifest.json')
        .writeAsStringSync(const JsonEncoder.withIndent(' ').convert(merged));
  }, timeout: const Timeout(Duration(minutes: 11)));
}

/// A dark frame that is pixel-identical to its light twin usually means the
/// app does not follow the platform brightness. Say so instead of leaving two
/// equal pictures unexplained.
void _flagIdenticalThemes(List<FrameResult> results) {
  final light = <String, FrameResult>{};
  for (final r in results) {
    if (!r.spec.dark) light[r.spec.id] = r;
  }
  for (final r in results) {
    if (!r.spec.dark || r.file.isEmpty) continue;
    final twin = light[r.spec.id.replaceFirst('__dark__', '__light__')];
    if (twin != null && twin.hash == r.hash && twin.pixels == r.pixels) {
      r.warnings.add(
        'identical to the light frame: the app does not follow platform '
        'brightness (set the theme in a state wrapper)',
      );
    }
  }
}
