import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';

class _ResponsiveProbe extends StatelessWidget {
  const _ResponsiveProbe();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return Scaffold(
      body: Center(child: Text(wide ? 'wide layout' : 'narrow layout')),
    );
  }
}

final _viewportCatalog = ScreenCatalog(
  app: () => const MaterialApp(home: _ResponsiveProbe()),
  shell: (child) => MaterialApp(home: child),
  screens: [Screen.widget('home', (context) => const _ResponsiveProbe())],
);

final _out = Directory.systemTemp.createTempSync('sc_viewport');

void main() {
  tearDownAll(() => _out.deleteSync(recursive: true));
  runScreenCatalog(
    _viewportCatalog,
    config: RunConfig(
      out: _out.path,
      devices: const ['phone-small', 'tablet'],
      themes: const ['light'],
    ),
  );

  test('phone and tablet frames differ in logical and framebuffer size', () {
    final manifest =
        jsonDecode(File('${_out.path}/manifest.json').readAsStringSync())
            as Map;
    final frames = (manifest['frames'] as List).cast<Map<String, Object?>>();
    final phone = frames.firstWhere((f) => f['device'] == 'phone-small');
    final tablet = frames.firstWhere((f) => f['device'] == 'tablet');
    expect(phone['pixels'], isNot(tablet['pixels']));
    expect(phone['logical_viewport'], isNot(tablet['logical_viewport']));
    expect(phone['hash'], isNot(tablet['hash']));
    final records = inspectRecords(manifest.cast<String, Object?>());
    expect(records.first['devices'], hasLength(2));
  });
}
