import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/compose.dart';
import 'package:screen_catalog/src/fonts.dart';

void main() {
  testWidgets(
      'declared text and icon families paint different glyphs rather than identical boxes',
      (tester) async {
    await tester.runAsync(() async {
      final report = await ensureFontsLoaded();
      expect(report.app, containsAll(['CatalogText', 'CatalogIcons']));
      Future<Uint8List> glyph(String family, String text) async {
        final image = await paintImage(64, 64, (canvas) {
          final p = (ui.ParagraphBuilder(
                  ui.ParagraphStyle(fontFamily: family, fontSize: 40))
                ..pushStyle(ui.TextStyle(color: const ui.Color(0xff000000)))
                ..addText(text))
              .build()
            ..layout(const ui.ParagraphConstraints(width: 64));
          canvas.drawParagraph(p, ui.Offset.zero);
          p.dispose();
        });
        final pixels = await rgbaOf(image);
        image.dispose();
        return pixels;
      }

      for (final entry in {
        'CatalogText': ['A', 'W'],
        'CatalogIcons': ['\ue88a', '\ue8b8']
      }.entries) {
        final a = await glyph(entry.key, entry.value[0]);
        final b = await glyph(entry.key, entry.value[1]);
        expect(a, isNot(equals(b)),
            reason: '${entry.key} must have distinct glyphs');
        expect(a, isNot(equals(await glyph(entry.key, '\uffff'))),
            reason: 'not missing-glyph tofu');
        expect(a.any((v) => v != 0), isTrue);
      }
    });
  });
}
