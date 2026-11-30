import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';

void main() {
  group('inspect evidence', () {
    test('classifies identical, changed and missing baselines', () {
      const threshold = 0.01;
      final identical = {
        'diff': {'ratio': 0, 'baseline_missing': false},
      };
      final changed = {
        'diff': {'ratio': 0.5, 'baseline_missing': false},
      };
      final missing = {
        'diff': {'ratio': null, 'baseline_missing': true},
      };
      expect(
        baselineInspectStatus(
          identical,
          threshold: threshold,
          baselineEnabled: true,
        ),
        BaselineInspectStatus.identical,
      );
      expect(
        baselineInspectStatus(
          changed,
          threshold: threshold,
          baselineEnabled: true,
        ),
        BaselineInspectStatus.changed,
      );
      expect(
        baselineInspectStatus(
          missing,
          threshold: threshold,
          baselineEnabled: true,
        ),
        BaselineInspectStatus.missing,
      );
      expect(
        baselineInspectStatus(
          identical,
          threshold: threshold,
          baselineEnabled: false,
        ),
        BaselineInspectStatus.none,
      );
      final mismatch = {
        'diff': {
          'ratio': 0,
          'baseline_missing': false,
          'dimension_mismatch': true,
        },
      };
      expect(
        baselineInspectStatus(
          mismatch,
          threshold: threshold,
          baselineEnabled: true,
        ),
        BaselineInspectStatus.changed,
      );
    });

    test('discovers phone and tablet siblings with viewport sizes', () {
      final records = inspectRecords(<String, Object?>{
        'config': {'threshold': 0, 'baseline': 'shots'},
        'inspect': {'baseline': true},
        'frames': [
          {
            'id': 'home__default__light__phone',
            'screen': 'home',
            'state': 'default',
            'theme': 'light',
            'device': 'phone',
            'pixels': '1206x2622',
            'logical_viewport': '402x874',
            'pixel_ratio': 3,
            'status': 'ok',
            'file': 'frames/a.png',
          },
          {
            'id': 'home__default__light__tablet',
            'screen': 'home',
            'state': 'default',
            'theme': 'light',
            'device': 'tablet',
            'pixels': '2064x2752',
            'logical_viewport': '1032x1376',
            'pixel_ratio': 2,
            'status': 'ok',
            'file': 'frames/b.png',
          },
        ],
      });
      expect(inspectVariantKey(records.first), inspectVariantKey(records.last));
      expect(records.first['devices'], hasLength(2));
      expect(records.first['framebuffer_w'], 1206);
      expect(records.last['logical_viewport'], '1032x1376');
    });

    test('records omit absolute paths and private URLs', () {
      final records = inspectRecords(<String, Object?>{
        'config': {'threshold': 0, 'baseline': 'shots'},
        'inspect': {'baseline': true},
        'frames': [
          {
            'id': 'home__default__light__phone',
            'screen': 'home',
            'state': 'default',
            'theme': 'light',
            'device': 'phone',
            'status': 'ok',
            'file': 'frames/home.png',
            'baseline_file': 'baseline/home.png',
            'diff': {'ratio': 0.1, 'file': 'diff/home.png'},
            'errors': <Object?>[],
            'warnings': <String>[],
            'media': [
              {'how': 'fixture', 'url': 'https://secret.example/x'},
            ],
          },
        ],
      });
      expect(records.single['current'], 'frames/home.png');
      expect(records.single['baseline'], 'baseline/home.png');
      expect(records.single['diff'], 'diff/home.png');
      expect(records.single['baseline_status'], 'changed');
      expect(records.single.containsKey('url'), isFalse);
    });

    test('attachBaselineSnapshots copies without mutating source', () {
      final root = Directory.systemTemp.createTempSync('sc_inspect');
      addTearDown(() => root.deleteSync(recursive: true));
      final baseline = Directory('${root.path}/approved')..createSync();
      final out = Directory('${root.path}/out')..createSync();
      final frame = Uint8List.fromList([
        137,
        80,
        78,
        71,
        13,
        10,
        26,
        10,
        0,
        0,
        0,
        0,
      ]);
      File('${baseline.path}/a__b__light__phone.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(frame);
      final before = File(
        '${baseline.path}/a__b__light__phone.png',
      ).lastModifiedSync().millisecondsSinceEpoch;
      final manifest = attachBaselineSnapshots(
        manifest: {
          'config': {'baseline': baseline.path, 'threshold': 0},
          'frames': [
            {
              'id': 'a__b__light__phone',
              'file': 'frames/a.png',
              'status': 'ok',
              'diff': {'ratio': 0, 'baseline_missing': false},
            },
          ],
        },
        baselineRoot: baseline.path,
        outRoot: out.path,
      );
      expect(
        File('${out.path}/baseline/a__b__light__phone.png').existsSync(),
        isTrue,
      );
      expect(
        File(
          '${baseline.path}/a__b__light__phone.png',
        ).lastModifiedSync().millisecondsSinceEpoch,
        before,
      );
      expect((manifest['inspect'] as Map)['backend'], 'absent');
      expect((manifest['inspect'] as Map)['identical'], 1);
    });
  });

  test('gallery embeds inspect viewer without leaking private paths', () {
    final html = buildGallery(<String, Object?>{
      'host': 'macos',
      'config': {'package_name': 'demo', 'threshold': 0, 'baseline': 'shots'},
      'inspect': {'baseline': true, 'backend': 'absent'},
      'totals': {'rendered': 1, 'errors': 0, 'changed': 0, 'ms': 100},
      'frames': [
        {
          'id': 'home__default__light__phone',
          'screen': 'home',
          'state': 'default',
          'theme': 'light',
          'device': 'phone',
          'locale': '',
          'text_scale': 1.0,
          'status': 'ok',
          'file': 'frames/home.png',
          'baseline_file': 'baseline/home.png',
          'pixels': '10x10',
          'ms': 10,
          'errors': <Object?>[],
          'warnings': <String>[],
          'diff': {
            'ratio': 0,
            'baseline_missing': false,
            'file': 'diff/home.png',
          },
        },
      ],
    });
    expect(html, contains('id="viewer"'));
    expect(html, contains('id="inspect-data"'));
    expect(html, contains('inspect-open'));
    expect(html, contains('id="device-switch"'));
    expect(html, contains('mode-pair'));
    expect(html, contains('matches baseline'));
    expect(html, contains('baseline/home.png'));
    expect(galleryPrivacyLeak(html), isNull);
    final start =
        html.indexOf('id="inspect-data">') + 'id="inspect-data">'.length;
    final end = html.indexOf('</script>', start);
    final records = jsonDecode(html.substring(start, end)) as List;
    expect(records.single['baseline'], 'baseline/home.png');
  });

  test('null paths stay JSON null and never become "null" strings', () {
    final manifest = <String, Object?>{
      'host': 'macos',
      'config': {'package_name': 'demo', 'threshold': 0},
      'totals': {'rendered': 1, 'errors': 0, 'ms': 50},
      'frames': [
        {
          'id': 'home__default__light__phone',
          'screen': 'home',
          'state': 'default',
          'theme': 'light',
          'device': 'phone',
          'locale': null,
          'text_scale': 1.0,
          'status': 'ok',
          'file': null,
          'framed': null,
          'baseline_file': null,
          'pixels': null,
          'ms': 10,
          'errors': <Object?>[],
          'warnings': <String>[],
          'diff': {
            'ratio': 0.125,
            'baseline_missing': false,
            'file': null,
            'changed_pixels': 12,
            'bbox': {'x': 2, 'y': 3, 'w': 4, 'h': 5},
          },
        },
      ],
    };
    final records = inspectRecords(manifest);
    expect(records.single['current'], isNull);
    expect(records.single['baseline'], isNull);
    expect(records.single['diff'], isNull);
    expect(records.single['changed_pixels'], 12);
    expect(records.single['diff_bbox'], {'x': 2, 'y': 3, 'w': 4, 'h': 5});

    final html = buildGallery(manifest);
    expect(html, isNot(contains('"null"')));
    expect(html, isNot(contains('src="null"')));
    expect(html, isNot(contains('>null · ')));
    expect(html, contains('--ok:#81c995'));
    expect(html, contains('id="split-slider"'));
    expect(html, contains('id="theme-toggle"'));
    expect(html, contains('if(viewer.hidden)lastFocus=document.activeElement'));
    expect(html, contains('Number.isFinite'));
  });
}
