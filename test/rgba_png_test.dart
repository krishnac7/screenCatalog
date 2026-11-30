import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';
import 'package:screen_catalog/src/png.dart';
import 'package:screen_catalog/src/compose.dart';

void main() {
  testWidgets('RGBA PNG preserves opaque and transparent pixels exactly',
      (tester) async {
    await tester.runAsync(() async {
      final bytes = Uint8List.fromList(
          [255, 0, 0, 255, 0, 0, 0, 0, 64, 128, 0, 128, 0, 255, 0, 255]);
      final encoded = encodeRgbaPng(bytes, 2, 2);
      final decoded = await decodeImage(encoded);
      expect(await rgbaOf(decoded), bytes);
      expect(readPngHeader(encoded).colorType, 6);
      decoded.dispose();
    });
  });

  test('diffRgba computes tight bbox, changedPixels, and draws border box', () {
    const w = 16;
    const h = 16;
    final before = Uint8List(w * h * 4);
    final after = Uint8List(w * h * 4);
    for (var i = 0; i < before.length; i += 4) {
      before[i] = 240;
      before[i + 1] = 240;
      before[i + 2] = 240;
      before[i + 3] = 255;
      after[i] = 240;
      after[i + 1] = 240;
      after[i + 2] = 240;
      after[i + 3] = 255;
    }

    final same = diffRgba(before, after, w, h);
    expect(same.changedPixels, 0);
    expect(same.ratio, 0);
    expect(same.bbox, isNull);
    expect(same.picture, isNull);

    // Mutate rectangle (5..7, 6..9) => bbox {x:5, y:6, w:3, h:4}, 12 pixels.
    for (var y = 6; y <= 9; y++) {
      for (var x = 5; x <= 7; x++) {
        final idx = (y * w + x) * 4;
        after[idx] = 10;
        after[idx + 1] = 20;
        after[idx + 2] = 30;
      }
    }
    final diff = diffRgba(before, after, w, h);
    expect(diff.changedPixels, 12);
    expect(diff.bbox, isNotNull);
    expect(diff.bbox!.toJson(), {'x': 5, 'y': 6, 'w': 3, 'h': 4});
    expect(diff.picture, isNotNull);

    // Changed pixels remain magenta (#FF00C8).
    final insideIdx = (7 * w + 6) * 4;
    expect(diff.picture!.sublist(insideIdx, insideIdx + 3), [0xFF, 0x00, 0xC8]);

    // Padded border (top edge y = 6 - 3 = 3, x = 5) is drawn in #0066FF.
    final boxIdx = (3 * w + 5) * 4;
    expect(diff.picture!.sublist(boxIdx, boxIdx + 3), [0x00, 0x66, 0xFF]);
  });

  test('FrameResult serializes and restores diff changed_pixels and bbox', () {
    const screen = Screen.route('home', '/');
    final spec = FrameSpec(
      screen: screen,
      state: const ScreenState('default'),
      dark: false,
      device: Device.builtIn.first,
      locale: '',
      textScale: 1.0,
    );
    final result = FrameResult(spec)
      ..file = 'frames/home.png'
      ..pixels = '100x200'
      ..diffRatio = 0.05
      ..diffFile = 'diff/home.png'
      ..diffChangedPixels = 42
      ..diffBbox = const {'x': 1, 'y': 2, 'w': 6, 'h': 7};

    final restored = FrameResult.fromJson(spec, result.toJson());
    expect(restored.diffChangedPixels, 42);
    expect(restored.diffBbox, {'x': 1, 'y': 2, 'w': 6, 'h': 7});
  });
}
