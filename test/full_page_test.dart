import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';
import 'package:screen_catalog/src/render.dart';
import 'package:screen_catalog/src/compose.dart';

void main() {
  for (final cap in [20000.0, 800.0]) {
    testWidgets('full page 60 lazy rows with cap $cap', (tester) async {
      final out = Directory.systemTemp.createTempSync('sc_full');
      addTearDown(() => out.deleteSync(recursive: true));
      final screen = Screen.widget(
          'list',
          (c) => ListView.builder(
              itemCount: 60,
              itemExtent: 50,
              padding: EdgeInsets.zero,
              itemBuilder: (c, i) => ColoredBox(
                  color: i == 59 ? const Color(0xFFFF0000) : Colors.blue,
                  child: Text('row $i'))));
      final catalog = ScreenCatalog(
          screens: [screen],
          emojiFallback: false,
          shell: (child) => MaterialApp(home: child));
      final r = await renderFrame(
          tester,
          RenderSession(
              catalog,
              RunConfig(
                  out: out.path,
                  fullPage: true,
                  fullPageMax: cap,
                  frame: true,
                  statusBar: true)),
          FrameSpec(
              screen: screen,
              state: ScreenState.base,
              dark: false,
              device:
                  const Device('small', width: 320, height: 400, pixelRatio: 1),
              locale: '',
              textScale: 1));
      expect(r.errors, isEmpty);
      expect(r.toJson()['full_page'], true);
      expect(r.framed, isEmpty);
      expect(r.toJson()['logical_height'], cap == 800 ? 800 : 3000);
      await tester.runAsync(() async {
        final image =
            await decodeImage(File('${out.path}/${r.file}').readAsBytesSync());
        expect(image.height, greaterThan(400));
        expect(image.height, lessThanOrEqualTo(cap));
        final rgba = await rgbaOf(image);
        final i = ((image.height - 10) * image.width + 200) * 4;
        if (cap > 3000) {
          expect(rgba.sublist(i, i + 3), [255, 0, 0]);
        } else {
          expect(r.warnings.join(' '), contains('full-page'));
        }
        image.dispose();
      });
    });
  }
}
