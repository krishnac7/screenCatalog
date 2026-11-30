import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';
import 'package:screen_catalog/src/png.dart';

final _root = Directory.systemTemp.createTempSync('sc_bmd');
final _out = '${_root.path}/run';
final _baseline = Directory('${_root.path}/baseline')..createSync();

void main() {
  tearDownAll(() => _root.deleteSync(recursive: true));
  final rgba = Uint8List(2064 * 2752 * 4)..fillRange(0, 2064 * 2752 * 4, 255);
  File('${_baseline.path}/home__default__light__phone-small.png')
      .writeAsBytesSync(encodeOpaquePng(rgba, 2064, 2752));
  runScreenCatalog(
    ScreenCatalog(
      app: () => const MaterialApp(home: Scaffold(body: Text('x'))),
      shell: (child) => MaterialApp(home: child),
      screens: [Screen.widget('home', (context) => const Text('x'))],
    ),
    config: RunConfig(
      out: _out,
      baseline: _baseline.path,
      devices: const ['phone-small'],
      themes: const ['light'],
    ),
  );

  test('wrong-size baseline is a dimension mismatch, not a golden match', () {
    final manifest =
        jsonDecode(File('$_out/manifest.json').readAsStringSync()) as Map;
    final frame = (manifest['frames'] as List).single as Map;
    final diff = (frame['diff'] as Map).cast<String, Object?>();
    expect(diff['dimension_mismatch'], isTrue);
    expect(diff['ratio'], 1);
    expect((manifest['totals'] as Map)['changed'], 1);
  });
}
