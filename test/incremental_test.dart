import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/config.dart';
import 'package:screen_catalog/src/incremental.dart';

void main() {
  test('digest tracks source closure and shaping inputs, not run bookkeeping',
      () {
    final root = Directory.systemTemp.createTempSync('sc_digest');
    addTearDown(() => root.deleteSync(recursive: true));
    void put(String path, String text) => File('${root.path}/$path')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(text);
    put('lib/a.dart', "import 'shared.dart';");
    put('lib/b.dart', 'const b = 1;');
    put('lib/shared.dart', 'const shared = 1;');
    put('test/screen_catalog.dart', 'catalog');
    put('pubspec.lock', 'lock');
    String digest(String source, [RunConfig config = const RunConfig()]) =>
        screenDigest(root: root.path, sources: [source], config: config);
    final a = digest('lib/a.dart');
    final b = digest('lib/b.dart');
    expect(
        digest('lib/a.dart',
            const RunConfig(jobs: '4', out: 'elsewhere', cliStartMs: 123)),
        a);
    put('lib/shared.dart', 'const shared = 2;');
    expect(digest('lib/a.dart'), isNot(a));
    expect(digest('lib/b.dart'), b);
    expect(digest('lib/b.dart', const RunConfig(themes: ['dark'])), isNot(b));
    expect(digest('lib/b.dart', const RunConfig(flutterVersion: 'different')),
        isNot(b));
    put('pubspec.lock', 'changed lock');
    expect(digest('lib/b.dart'), isNot(b));
  });
}
