@Tags(['e2e'])
@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/compose.dart';

Future<T> _withMediaFixtureLock<T>(Future<T> Function() action) async {
  final lockFile = File('fixtures/media/.dart_tool/e2e.lock')
    ..parent.createSync(recursive: true);
  final raf = lockFile.openSync(mode: FileMode.write);
  try {
    await raf.lock(FileLock.blockingExclusive);
    return await action();
  } finally {
    try {
      await raf.unlock();
    } finally {
      raf.closeSync();
    }
  }
}

void main() {
  testWidgets('media fixture renders with honest provenance and decoded pixels',
      (tester) async {
    await tester.runAsync(() => _withMediaFixtureLock(() async {
          final out = Directory.systemTemp.createTempSync('media_fixture');
          try {
            var get = await Process.run('flutter', ['pub', 'get', '--offline'],
                workingDirectory: 'fixtures/media');
            if (get.exitCode != 0) {
              get = await Process.run('flutter', ['pub', 'get'],
                  workingDirectory: 'fixtures/media');
            }
            expect(get.exitCode, 0, reason: '${get.stdout}\n${get.stderr}');
            final run = await Process.run(
                'dart',
                [
                  'run',
                  'screen_catalog',
                  '--out',
                  out.path,
                  '--theme',
                  'light'
                ],
                workingDirectory: 'fixtures/media');
            expect(run.exitCode, 0, reason: '${run.stdout}\n${run.stderr}');
            final manifest =
                jsonDecode(File('${out.path}/manifest.json').readAsStringSync())
                    as Map;
            final frame = (manifest['frames'] as List).single as Map;
            expect(frame['status'], 'ok');
            final media = (frame['media'] as List).cast<Map>();
            expect(
                media.map((m) => m['how']),
                containsAll([
                  'placeholder',
                  'placeholder-tile',
                  'stand-in-map',
                  'placeholder-avatar'
                ]));
            final image = await decodeImage(
                File('${out.path}/${frame['file']}').readAsBytesSync());
            final rgba = await rgbaOf(image);
            List<int> pixel(int x, int y) => rgba.sublist(
                (y * image.width + x) * 4, (y * image.width + x) * 4 + 4);
            expect(pixel(30, 150), [230, 40, 60, 255],
                reason: 'asset SVG paints its red rectangle');
            expect(pixel(230, 150), isNot([255, 255, 255, 255]),
                reason: 'network SVG placeholder decodes');
            expect(pixel(30, 30), isNot([255, 255, 255, 255]),
                reason: 'network image decodes');
            expect(pixel(150, 460), [26, 179, 77, 255],
                reason: 'Lottie asset paints at settle time');
            // CachedNetworkImage is not claimed: sqflite's Dart factory is not
            // registered in flutter test; channel answers cannot initialize it.
            final map = media.singleWhere((m) => m['how'] == 'stand-in-map');
            expect(map['markers'], 2);
            expect(map['marker_source'], 'GoogleMap widget');
            final blur = pixel(225, 450);
            expect(blur.first, inExclusiveRange(10, 245),
                reason: 'blur mixes black and white stripes');
            expect(pixel(325, 450).first, anyOf(0, 255),
                reason: 'unblurred control stays sharp');
            image.dispose();
          } finally {
            out.deleteSync(recursive: true);
          }
        }));
  });
}
