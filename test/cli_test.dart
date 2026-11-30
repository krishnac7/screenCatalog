import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/cli.dart';

Map<String, Object?> _manifest({
  int planned = 2,
  int errors = 0,
  int? changed,
  List<String> problems = const [],
  List<String>? changedFiles,
  bool listOnly = false,
}) =>
    {
      'problems': [...problems],
      'config': {'changed_files': changedFiles, 'list_only': listOnly},
      'totals': {'planned': planned, 'errors': errors, 'changed': changed},
      'frames': <Map<String, Object?>>[],
    };

void main() {
  group('parseArgs', () {
    test('reads screens, values and flags', () {
      final o = parseArgs([
        'home,settings',
        'bed',
        '--theme=dark',
        '--device',
        'tablet',
        '--json'
      ]);
      expect(o.screens, ['home', 'settings', 'bed']);
      expect(o.values, {'theme': 'dark', 'device': 'tablet'});
      expect(o.flags, {'json'});
    });

    test('collects repeated options', () {
      final o = parseArgs([
        '--dart-define', 'ENV=dev', '--dart-define=API=http://x', //
        '--target', 'lib/main_dev.dart',
      ]);
      expect(o.repeated['dart-define'], ['ENV=dev', 'API=http://x']);
      final c = configFrom(o);
      expect(c.dartDefines, ['ENV=dev', 'API=http://x']);
      expect(c.target, 'lib/main_dev.dart');
      expect(
        () => configFrom(parseArgs(['--dart-define', 'NOVALUE'])),
        throwsFormatException,
      );
    });

    test('rejects unknown options and missing values', () {
      expect(() => parseArgs(['--nope']), throwsFormatException);
      expect(() => parseArgs(['--out']), throwsFormatException);
      expect(() => parseArgs(['--json=1']), throwsFormatException);
      expect(() => parseArgs(['-x']), throwsFormatException);
    });
  });

  group('configFrom', () {
    test('defaults to both themes on the phone', () {
      final c = configFrom(parseArgs([]));
      expect(c.themes, ['light', 'dark']);
      expect(c.devices, ['phone']);
      expect(c.out, 'build/screen_catalog');
      expect(c.stubPlugins, isTrue);
    });

    test('a store-only run renders only the store devices', () {
      final c = configFrom(parseArgs(['--store', 'ios,play']));
      expect(c.devices, isEmpty);
      expect(c.store, ['ios', 'play']);
    });

    test('rejects bad values with a message', () {
      for (final args in [
        ['--theme', 'sepia'],
        ['--text-scale', 'big'],
        ['--threshold', '2'],
        ['--caption-position', 'left'],
        ['--store', 'windows-phone'],
        ['--store-background', 'blue'],
      ]) {
        expect(() => configFrom(parseArgs(args)), throwsFormatException,
            reason: '$args');
      }
    });
  });

  group('parseTestFailures', () {
    test('maps failed tests to their first error', () {
      const log = '''
{"type":"testStart","test":{"id":3,"name":"render home__default__light__phone"}}
{"type":"error","testID":3,"error":"A Timer is still pending","isFailure":false}
{"type":"testDone","testID":3,"result":"error","hidden":false}
{"type":"testStart","test":{"id":4,"name":"render bed__default__light__phone"}}
{"type":"testDone","testID":4,"result":"success","hidden":false}
not json
''';
      expect(parseTestFailures(log), {
        'render home__default__light__phone': 'A Timer is still pending',
      });
    });
  });

  group('mergeTestFailures', () {
    test('a frame that never reported becomes an error', () {
      final m = _manifest();
      mergeTestFailures(
          m, {'render ghost__default__dark__phone': 'Boom\nstack'});
      final frame = (m['frames']! as List).single as Map;
      expect(frame['status'], 'error');
      expect(frame['screen'], 'ghost');
      expect(frame['errors'], ['did not finish: Boom']);
      expect((m['totals']! as Map)['errors'], 1);
    });

    test('a failure after capture becomes a warning', () {
      final m = _manifest();
      (m['frames']! as List).add({
        'id': 'home__default__light__phone',
        'status': 'ok',
        'errors': <String>[],
        'warnings': <String>[],
      });
      mergeTestFailures(m,
          {'render home__default__light__phone': 'A Timer is still pending'});
      final frame = (m['frames']! as List).single as Map;
      expect(frame['status'], 'ok');
      expect(frame['warnings'], ['after capture: A Timer is still pending']);
      expect((m['totals']! as Map)['errors'], 0);
    });
  });

  group('exitCodeFor', () {
    test(
        'ok',
        () =>
            expect(exitCodeFor(_manifest(), failOnDiff: false), ExitCodes.ok));
    test('frame errors', () {
      expect(exitCodeFor(_manifest(errors: 1), failOnDiff: false),
          ExitCodes.frameErrors);
    });
    test('fails closed on zero frames', () {
      expect(exitCodeFor(_manifest(planned: 0), failOnDiff: false),
          ExitCodes.noScreens);
    });
    test('zero frames is fine when --changed found nothing affected', () {
      expect(
        exitCodeFor(_manifest(planned: 0, changedFiles: ['README.md']),
            failOnDiff: false),
        ExitCodes.ok,
      );
    });
    test('problems fail closed', () {
      expect(
        exitCodeFor(_manifest(problems: ['unknown screen "x"']),
            failOnDiff: false),
        ExitCodes.noScreens,
      );
    });
    test('differences only fail when asked', () {
      expect(
          exitCodeFor(_manifest(changed: 2), failOnDiff: false), ExitCodes.ok);
      expect(exitCodeFor(_manifest(changed: 2), failOnDiff: true),
          ExitCodes.differs);
    });
  });

  group('runCli without flutter', () {
    test('--help and --version exit 0', () async {
      final out = StringBuffer();
      expect(await runCli(['--help'], out: out), 0);
      expect('$out', contains('Exit codes'));
      expect('$out', contains('dart run sc'));
      expect(await runCli(['--version'], out: out), 0);
    });

    test('bad usage exits 2', () async {
      final err = StringBuffer();
      expect(await runCli(['--bogus'], err: err), ExitCodes.usage);
      expect('$err', contains('unknown option --bogus'));
    });

    test('resolveInputPath honors File.isAbsolute and relative joins', () {
      final abs = Directory.systemTemp.path;
      expect(resolveInputPath('/proj', abs), abs);
      expect(resolveInputPath('/proj', 'config/set.json'),
          '/proj/config/set.json');
    });

    test('cleanupStaleShardEntries deletes only .screen_catalog_shard_*.dart',
        () {
      final root = Directory.systemTemp.createTempSync('sc_shard_clean');
      addTearDown(() => root.deleteSync(recursive: true));
      final testDir = Directory('${root.path}/test')..createSync();
      final stale0 = File('${testDir.path}/.screen_catalog_shard_0.dart')
        ..writeAsStringSync('stale');
      final stale1 = File('${testDir.path}/.screen_catalog_shard_12.dart')
        ..writeAsStringSync('stale');
      final keep = File('${testDir.path}/widget_test.dart')
        ..writeAsStringSync('keep');

      cleanupStaleShardEntries(root.path);

      expect(stale0.existsSync(), isFalse);
      expect(stale1.existsSync(), isFalse);
      expect(keep.existsSync(), isTrue);
    });

    test('jsonFrameForCli prefixes baseline_file and diff.file consistently',
        () {
      final formatted = jsonFrameForCli({
        'id': 'home__default__light__phone',
        'steps': <Object?>[],
        'hash': 'abc',
        'screen': 'home',
        'state': 'default',
        'theme': 'light',
        'device': 'phone',
        'status': 'ok',
        'file': 'frames/home.png',
        'framed': 'framed/home.png',
        'baseline_file': 'baseline/home.png',
        'errors': <Object?>[],
        'warnings': <Object?>[],
        'media': <Object?>[],
        'diff': {
          'ratio': 0.1,
          'file': 'diff/home.png',
          'changed_pixels': 8,
          'bbox': {'x': 1, 'y': 2, 'w': 3, 'h': 4},
        },
        'store': [
          {'target': 'ios', 'file': 'store/home.png'},
        ],
      }, 'out_dir');

      expect(formatted['file'], 'out_dir/frames/home.png');
      expect(formatted['framed'], 'out_dir/framed/home.png');
      expect(formatted['baseline_file'], 'out_dir/baseline/home.png');
      expect(formatted['diff'], {
        'ratio': 0.1,
        'file': 'out_dir/diff/home.png',
        'changed_pixels': 8,
        'bbox': {'x': 1, 'y': 2, 'w': 3, 'h': 4},
      });
      expect((formatted['store'] as List).single, {
        'target': 'ios',
        'file': 'out_dir/store/home.png',
      });

      final empty = jsonFrameForCli({
        'id': 'err',
        'steps': <Object?>[],
        'hash': '',
        'screen': 'err',
        'state': 'default',
        'theme': 'light',
        'device': 'phone',
        'status': 'error',
        'file': null,
        'errors': <Object?>['boom'],
        'warnings': <Object?>[],
        'media': <Object?>[],
      }, 'out_dir');
      expect(empty['file'], '');
      expect(empty.containsKey('baseline_file'), isFalse);
    });
  });
}
