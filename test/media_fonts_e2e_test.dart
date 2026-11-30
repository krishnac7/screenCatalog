@Tags(['e2e'])
@Timeout(Duration(minutes: 5))
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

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
  test('a fixture custom family and icon font render glyphs, not boxes',
      () async {
    await _withMediaFixtureLock(() async {
      var get = await Process.run('flutter', ['pub', 'get', '--offline'],
          workingDirectory: 'fixtures/media');
      if (get.exitCode != 0) {
        get = await Process.run('flutter', ['pub', 'get'],
            workingDirectory: 'fixtures/media');
      }
      expect(get.exitCode, 0, reason: '${get.stdout}\n${get.stderr}');
      final run = await Process.run('flutter', ['test', 'test/fonts_test.dart'],
          workingDirectory: 'fixtures/media');
      expect(run.exitCode, 0, reason: '${run.stdout}\n${run.stderr}');
    });
  });
}
