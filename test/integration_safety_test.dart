import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';

void main() {
  final catalog =
      ScreenCatalog(screens: [Screen.widget('home', (_) => const SizedBox())]);
  test('normal locale and scale plan, with finite output bounds', () {
    expect(
        planFrames(
                catalog, const RunConfig(locales: ['en-US'], textScales: [1.3]))
            .problems,
        isEmpty);
    expect(
        planFrames(catalog, const RunConfig(textScales: [double.nan])).problems,
        isNotEmpty);
    expect(planFrames(catalog, const RunConfig(fullPageMax: 20001)).problems,
        isNotEmpty);
  });
  test('shard restoration retains media and step provenance', () {
    final spec = planFrames(catalog, const RunConfig()).frames.first;
    final original = FrameResult(spec)
      ..file = 'frames/home.png'
      ..hash = '0123456789abcdef'
      ..strip = 'strips/home.png'
      ..logicalHeight = 1200;
    original.media.add({'kind': 'image', 'how': 'placeholder'});
    original.steps.add({'index': 1, 'status': 'ok'});
    final restored = FrameResult.fromJson(spec, original.toJson());
    expect(restored.media, original.media);
    expect(restored.steps, original.steps);
    expect(restored.strip, original.strip);
    expect(restored.logicalHeight, 1200);
  });
  test('manifest redacts define values', () {
    final manifest = buildManifest(
        config: const RunConfig(dartDefines: ['MODE=demo']),
        plan: planFrames(catalog, const RunConfig()),
        results: [],
        session: null,
        catalog: catalog,
        wallMilliseconds: 0);
    expect((manifest['config'] as Map)['dart_defines'], ['MODE=<redacted>']);
  });
}
