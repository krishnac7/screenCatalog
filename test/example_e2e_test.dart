// Runs the command line tool on the example app, the way a user or a CI job
// does: a real `flutter test` child process. Slower than the other tests.
@Tags(['e2e'])
@Timeout(Duration(minutes: 10))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/cli.dart';

void main() {
  final example = '${Directory.current.path}/example';
  late Directory out;

  setUpAll(() {
    out = Directory.systemTemp.createTempSync('sc_e2e');
    var pubGet = Process.runSync('flutter', ['pub', 'get', '--offline'],
        workingDirectory: example);
    if (pubGet.exitCode != 0) {
      pubGet =
          Process.runSync('flutter', ['pub', 'get'], workingDirectory: example);
    }
    expect(pubGet.exitCode, 0, reason: '${pubGet.stderr}');
  });
  tearDownAll(() => out.deleteSync(recursive: true));

  Future<(int, Map<String, Object?>)> run(List<String> args) async {
    final buffer = StringBuffer();
    final code = await runCli([...args, '--json'],
        root: example, out: buffer, err: StringBuffer());
    return (code, (jsonDecode('$buffer') as Map).cast<String, Object?>());
  }

  test('incremental reuses 12 frames and invalidates only a changed screen',
      () async {
    final args = ['--incremental', '--out', '${out.path}/incremental'];
    final first = await run(args);
    expect(first.$1, 0, reason: '${first.$2}');
    final second = await run([...args, '--jobs', '2']);
    expect(second.$1, 0, reason: '${second.$2}');
    expect((second.$2['totals'] as Map)['rendered'], 0);
    expect((second.$2['totals'] as Map)['reused'], 12);
    final source = File('$example/lib/screens/settings_screen.dart');
    final original = source.readAsStringSync();
    try {
      source.writeAsStringSync('$original\n// incremental invalidation test\n');
      final third = await run(args);
      expect(third.$1, 0, reason: '${third.$2}');
      expect((third.$2['totals'] as Map)['rendered'], 12);
      expect((third.$2['totals'] as Map)['reused'], 0);
      final frames = (third.$2['frames'] as List).cast<Map>();
      File('${frames.first['file']}').deleteSync();
      final fourth = await run(args);
      expect(fourth.$1, 0, reason: '${fourth.$2}');
      expect((fourth.$2['totals'] as Map)['rendered'], 2);
    } finally {
      source.writeAsStringSync(original);
    }
  });

  test('automatic jobs and empty shards keep one selected frame', () async {
    for (final jobs in ['auto', '4']) {
      final result = await run([
        'settings',
        '--theme',
        'light',
        '--jobs',
        jobs,
        '--out',
        '${out.path}/small-$jobs'
      ]);
      expect(result.$1, 0, reason: '${result.$2}');
      expect((result.$2['frames'] as List).length, 1);
      expect((result.$2['timing'] as Map)['jobs'], jobs == 'auto' ? 1 : 4);
    }
  });

  test('--jobs 2 preserves the 12 frames and pixel hashes', () async {
    final one = await run(['--jobs', '1', '--out', '${out.path}/j1']);
    final two = await run(['--jobs', '2', '--out', '${out.path}/j2']);
    expect(one.$1, 0, reason: '${one.$2}');
    expect(two.$1, 0, reason: '${two.$2}');
    final a = (one.$2['frames'] as List).cast<Map>();
    final b = (two.$2['frames'] as List).cast<Map>();
    expect(a.length, 12);
    expect(b.map((f) => f['id']), a.map((f) => f['id']));
    expect(b.map((f) => f['hash']), a.map((f) => f['hash']));
    expect(a.every((f) => RegExp(r'^[0-9a-f]{16}$').hasMatch('${f['hash']}')),
        isTrue);
    for (var i = 0; i < a.length; i++) {
      expect(File('${b[i]['file']}').readAsBytesSync(),
          File('${a[i]['file']}').readAsBytesSync());
    }
    final manifest =
        jsonDecode(File('${two.$2['manifest']}').readAsStringSync()) as Map;
    expect(manifest['sheet_cells'], 12);
    expect((manifest['timing'] as Map)['jobs'], 2);
    expect(File('${two.$2['contact_sheet']}').existsSync(), isTrue);
    expect(
        Directory('$example/test')
            .listSync()
            .where((f) => f.path.contains('.screen_catalog_shard_')),
        isEmpty);
  });

  test(
      'the example renders, and a second run matches the first pixel for pixel',
      () async {
    final first = await run([
      'home', 'bed', '--state', 'all', '--out', '${out.path}/a', //
      '--baseline', '${out.path}/baseline', '--update-baseline',
    ]);
    expect(first.$1, ExitCodes.ok, reason: '${first.$2}');
    final frames = (first.$2['frames']! as List).cast<Map<String, Object?>>();
    expect(frames.length, 2 * 4 * 2);
    expect(frames.every((f) => f['status'] == 'ok'), isTrue);
    expect(frames.every((f) => File('${f['file']}').existsSync()), isTrue);
    expect(File('${first.$2['contact_sheet']}').existsSync(), isTrue);
    final galleryHtml = File('${first.$2['gallery']}').readAsStringSync();
    expect(galleryHtml, contains('<figure'));
    expect(galleryHtml, contains('id="viewer"'));
    expect(galleryHtml, contains('inspect-open'));
    expect(galleryHtml, contains('id="device-switch"'));
    final baselineManifest = jsonDecode(
      File('${first.$2['manifest']}').readAsStringSync(),
    ) as Map;
    expect((baselineManifest['inspect'] as Map)['baseline'], isTrue);
    expect(
      Directory('${out.path}/a/baseline').listSync().whereType<File>().length,
      greaterThan(0),
    );

    final second = await run([
      'home', 'bed', '--state', 'all', '--out', '${out.path}/b', //
      '--baseline', '${out.path}/baseline', '--fail-on-diff',
    ]);
    expect(second.$1, ExitCodes.ok, reason: '${second.$2}');
    expect((second.$2['totals']! as Map)['changed'], 0);
  });

  test('dart defines reach the app, and a second entry point scaffolds',
      () async {
    final plain =
        await run(['settings', '--theme', 'light', '--out', '${out.path}/d1']);
    final staged = await run([
      'settings', '--theme', 'light', '--out', '${out.path}/d2', //
      '--dart-define', 'PLOT_ENV=staging',
    ]);
    expect(plain.$1, ExitCodes.ok);
    expect(staged.$1, ExitCodes.ok);
    String file(Map<String, Object?> r) =>
        '${((r['frames']! as List).single as Map)['file']}';
    expect(
      File(file(staged.$2)).readAsBytesSync(),
      isNot(equals(File(file(plain.$2)).readAsBytesSync())),
      reason: 'the settings screen prints PLOT_ENV',
    );

    const catalog = 'test/screen_catalog_staging.dart';
    final generated = File('$example/$catalog');
    addTearDown(() {
      if (generated.existsSync()) generated.deleteSync();
    });
    final second = await run([
      'home', '--theme', 'light', '--out', '${out.path}/d3', //
      '--target', 'lib/main_staging.dart', '--catalog', catalog,
    ]);
    expect(second.$1, ExitCodes.ok, reason: '${second.$2}');
    expect(generated.readAsStringSync(), contains('LongTextGarden()'));
    expect(generated.readAsStringSync(),
        contains('package:plot_journal/main_staging.dart'));
  });

  test('sets execute requests, selectors filter, and overview is written',
      () async {
    final set = File('${out.path}/set.json')
      ..writeAsStringSync(jsonEncode({
        'themes': ['light'],
        'requests': [
          {
            'id': 'sort-open',
            'screen': 'home',
            'steps': [
              {
                'tap': {'tooltip': 'Sort beds'}
              }
            ]
          }
        ]
      }));
    final requested =
        await run(['--set', set.path, '--out', '${out.path}/request']);
    expect(requested.$1, ExitCodes.ok, reason: '${requested.$2}');
    final frame = (requested.$2['frames'] as List).single as Map;
    expect((frame['steps'] as List).first['status'], 'ok');
    final plain =
        await run(['home', '--theme', 'light', '--out', '${out.path}/plain']);
    expect(frame['hash'],
        isNot(((plain.$2['frames'] as List).single as Map)['hash']));
    final selected =
        await run(['--screens', 'se*', '--out', '${out.path}/selected']);
    expect(selected.$1, ExitCodes.ok);
    expect(
        (selected.$2['frames'] as List).every((f) => f['screen'] == 'settings'),
        isTrue);
    expect(File('${selected.$2['overview']}').existsSync(), isTrue);
  });

  test('YAML sets drive capture-each and full-page through the CLI', () async {
    final set = File('${out.path}/journey.yml')
      ..writeAsStringSync('''themes: [light]
requests:
  - id: yaml-journey
    screen: home
    capture: each
    steps:
      - tap:
          tooltip: Sort beds
      - capture: sorted
''');
    final result = await run([
      '--set',
      set.path,
      '--full-page',
      '--frame',
      '--out',
      '${out.path}/yaml'
    ]);
    expect(result.$1, ExitCodes.ok, reason: '${result.$2}');
    final frame = (result.$2['frames'] as List).single as Map;
    expect(frame['full_page'], true);
    expect(frame['logical_height'], isA<num>());
    expect(frame['framed'], isNull);
    expect(File(frame['strip'] as String).existsSync(), true);
    final steps = frame['steps'] as List;
    expect(steps, hasLength(2));
    for (final step in steps.cast<Map>()) {
      expect(step['status'], 'ok');
      expect(File('${result.$2['out']}/${step['file']}').existsSync(), true);
    }
  });

  test('an unknown screen fails closed with exit 3', () async {
    final result = await run(['no-such-screen', '--out', '${out.path}/c']);
    expect(result.$1, ExitCodes.noScreens);
    expect('${result.$2['problems']}',
        contains('unknown screen "no-such-screen"'));
  });
}
