import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/changed.dart';
import 'package:screen_catalog/src/config.dart';
import 'package:screen_catalog/src/fonts.dart';
import 'package:screen_catalog/src/gallery.dart';
import 'package:screen_catalog/src/png.dart';
import 'package:screen_catalog/src/stores.dart';

void main() {
  group('png', () {
    test('writes an RGB image with no alpha channel', () {
      final rgba = Uint8List.fromList(
          [255, 0, 0, 255, 0, 255, 0, 10, 0, 0, 255, 255, 9, 9, 9, 0]);
      final png = encodeOpaquePng(rgba, 2, 2);
      final header = readPngHeader(png);
      expect(header.width, 2);
      expect(header.height, 2);
      expect(header.colorType, 2, reason: '2 is truecolour without alpha');
      // The pixel data survives: inflate IDAT and compare.
      final idatStart = png.indexOf(0x49, 33); // 'I' of IDAT
      final length = ByteData.sublistView(png).getUint32(idatStart - 4);
      final raw =
          zlib.decode(png.sublist(idatStart + 4, idatStart + 4 + length));
      expect(raw, [0, 255, 0, 0, 0, 255, 0, 0, 0, 0, 255, 9, 9, 9]);
    });

    test('rejects a buffer of the wrong size', () {
      expect(() => encodeOpaquePng(Uint8List(5), 2, 2), throwsArgumentError);
    });

    test('diff counts changed pixels and tolerates small noise', () {
      final a = Uint8List.fromList([10, 10, 10, 255, 200, 200, 200, 255]);
      final b = Uint8List.fromList([11, 10, 10, 255, 100, 200, 200, 255]);
      final d = diffRgba(a, b, 2, 1);
      expect(d.changedPixels, 1);
      expect(d.ratio, 0.5);
      expect(d.picture!.sublist(4, 8), [0xFF, 0x00, 0xC8, 0xFF]);
      expect(diffRgba(a, a, 2, 1).picture, isNull);
      expect(diffRgba(a, Uint8List(4), 2, 1).ratio, 1);
    });
  });

  group('config', () {
    test('round trips through JSON', () {
      const c = RunConfig(
        out: '/tmp/x',
        screens: ['home'],
        states: ['all'],
        themes: ['dark'],
        devices: ['tablet'],
        locales: ['de-DE'],
        textScales: [1, 1.3],
        frame: true,
        baseline: 'base',
        threshold: 0.01,
        changedFiles: ['lib/a.dart'],
        store: ['ios'],
        captionPosition: 'bottom',
        network: true,
        gitSha: 'abc',
        packageName: 'demo',
      );
      expect(RunConfig.fromJson(c.toJson()).toJson(), c.toJson());
    });

    test('unknown keys are ignored and defaults hold', () {
      final c = RunConfig.fromJson({'future_option': 1});
      expect(c.themes, ['light', 'dark']);
      expect(c.changedFiles, isNull);
    });
  });

  group('store targets', () {
    test('ios and play select the required classes at the published sizes', () {
      final t = StoreTarget.resolve(['ios', 'play']);
      expect(t.map((x) => '${x.id} ${x.width}x${x.height}'), [
        'ios-phone 1206x2622',
        'play-phone 1080x1920',
      ]);
      expect(t.first.folder, 'fastlane/screenshots/{locale}');
      expect(t.last.folder,
          'fastlane/metadata/android/{locale}/images/phoneScreenshots');
    });

    test('duplicates collapse and unknown names throw', () {
      expect(StoreTarget.resolve(['ios', 'ios-phone', 'all']).length,
          StoreTarget.all.length);
      expect(() => StoreTarget.resolve(['kindle']), throwsArgumentError);
    });

    test('play phone sizes are 9:16 and inside the published limits', () {
      for (final t in StoreTarget.all.where((t) => t.store == 'play')) {
        expect(t.width * 16, t.height * 9, reason: t.id);
        expect(t.width, greaterThanOrEqualTo(320));
        expect(t.height, lessThanOrEqualTo(3840));
      }
    });
  });

  group('changed', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('sc_changed');
      void write(String path, String text) => File('${dir.path}/$path')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(text);
      write('lib/main.dart',
          "import 'package:demo/a.dart';\nimport 'package:other/o.dart';\nimport 'dart:io';\n");
      write('lib/a.dart', "import 'src/b.dart';\nexport 'src/c.dart';\n");
      write('lib/src/b.dart', "import '../a.dart';\npart 'b.g.dart';\n");
      write('lib/src/c.dart', '');
      write('lib/src/unrelated.dart', '');
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('closure follows imports, exports and parts, and survives cycles', () {
      expect(importClosure(dir.path, 'lib/main.dart', 'demo'), {
        'lib/main.dart',
        'lib/a.dart',
        'lib/src/b.dart',
        'lib/src/b.g.dart',
        'lib/src/c.dart',
      });
    });

    test('a screen is affected only by files it reaches', () {
      bool affected(List<String> sources, String changed) => screenIsAffected(
            root: dir.path,
            sources: sources,
            changed: [changed],
            packageName: 'demo',
          );
      expect(affected(['lib/a.dart'], 'lib/src/c.dart'), isTrue);
      expect(affected(['lib/a.dart'], 'lib/src/unrelated.dart'), isFalse);
      expect(affected([], 'lib/src/b.dart'), isTrue,
          reason: 'no sources means lib/main.dart');
    });

    test('explicit sources ignore files only reachable via lib/main.dart', () {
      File('${dir.path}/lib/only_in_main.dart').writeAsStringSync('');
      File('${dir.path}/lib/main.dart').writeAsStringSync(
        "import 'package:demo/a.dart';\nimport 'package:demo/only_in_main.dart';\n",
      );
      expect(
        screenIsAffected(
          root: dir.path,
          sources: ['lib/a.dart'],
          changed: ['lib/only_in_main.dart'],
          packageName: 'demo',
        ),
        isFalse,
      );
      expect(
        screenIsAffected(
          root: dir.path,
          sources: const [],
          changed: ['lib/only_in_main.dart'],
          packageName: 'demo',
        ),
        isTrue,
      );
    });

    test('pubspec, assets and the catalog touch everything', () {
      expect(
          changeTouchesEverything(['pubspec.yaml'], 'test/screen_catalog.dart'),
          isTrue);
      expect(
          changeTouchesEverything(
              ['assets/logo.png'], 'test/screen_catalog.dart'),
          isTrue);
      expect(
          changeTouchesEverything(
              ['test/screen_catalog.dart'], 'test/screen_catalog.dart'),
          isTrue);
      expect(
          changeTouchesEverything(
              ['lib/a.dart', 'README.md'], 'test/screen_catalog.dart'),
          isFalse);
    });
  });

  test(
      'emoji detection covers pictographs, arrows and joiners but not plain text',
      () {
    expect(needsEmojiFallback('Send the invoice 🧾'), isTrue);
    expect(needsEmojiFallback('Next →'), isTrue);
    expect(needsEmojiFallback('© 2026'), isTrue);
    expect(needsEmojiFallback('Überraschung, naïve, 日本語'), isFalse);
  });

  test('gallery links generated summaries and describes observed stand-ins',
      () {
    final html = buildGallery({
      'overview': 'overview.png',
      'contact_sheet': 'contact_sheet.png',
      'stubbed_channels': ['map<view>'],
      'warnings': ['Used local fixtures'],
    });
    expect(html, contains('href="overview.png"'));
    expect(html, contains('href="contact_sheet.png"'));
    expect(html, contains('href="manifest.json"'));
    expect(html, contains('map&lt;view&gt;'));
    expect(html, contains('Used local fixtures'));

    final empty = buildGallery({'overview': '../missing.png'});
    expect(empty, isNot(contains('href="../missing.png"')));
    expect(empty, isNot(contains('href="overview.png"')));
    expect(empty, isNot(contains('Plugin stand-ins')));
  });

  test('gallery escapes text and links pictures relatively', () {
    final html = buildGallery({
      'git_sha': 'abc1234',
      'flutter': '3.41.4',
      'host': 'macos',
      'config': {'package_name': 'demo<script>', 'threshold': 0.0},
      'totals': {'rendered': 1, 'errors': 1, 'changed': 1, 'ms': 1500},
      'frames': [
        {
          'id': 'home__default__light__phone',
          'screen': 'home',
          'state': 'default',
          'theme': 'light',
          'device': 'phone',
          'locale': '',
          'text_scale': 1.0,
          'status': 'error',
          'file': 'frames/home__default__light__phone.png',
          'pixels': '1206x2622',
          'ms': 700,
          'media': [
            {'how': 'stand-in-map', 'markers': 2},
            {'how': 'placeholder-avatar', 'url': 'private-site.invalid/x'},
          ],
          'errors': ['Bad <state>'],
          'warnings': <String>[],
          'diff': {
            'ratio': 0.25,
            'baseline_missing': false,
            'file': 'diff/home.png'
          },
        },
      ],
    });
    expect(html, contains('Offline map substitute (2 markers)'));
    expect(html, contains('Generated avatar placeholder'));
    expect(html, isNot(contains('private-site.invalid')));
    expect(html, contains('demo&lt;script&gt;'));
    expect(html, isNot(contains('demo<script>')));
    expect(html, contains('src="frames/home__default__light__phone.png"'));
    expect(html, contains('inspect-open'));
    expect(html, contains('difference in inspect view'));
    expect(html, contains('id="device-switch"'));
    expect(html, contains('mode-pair'));
    expect(html, contains('Bad &lt;state&gt;'));
    expect(html, contains('changed 25.00%'));
    expect(html, isNot(contains('http://')));
    expect(html, isNot(contains('https://')));
  });
}
