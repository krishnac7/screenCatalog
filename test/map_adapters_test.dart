import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';
import 'package:screen_catalog/src/media/map_adapters.dart';
import 'package:screen_catalog/src/render.dart';
import 'package:screen_catalog/src/compose.dart';

class Point {
  const Point(this.latitude, this.longitude);
  final double latitude, longitude;
}

class Camera {
  const Camera(this.target, this.zoom);
  final Point target;
  final double zoom;
}

class Pin {
  const Pin(this.position);
  final Point position;
}

class GoogleMap extends StatelessWidget {
  const GoogleMap({super.key});
  Camera get initialCameraPosition => const Camera(Point(0, 0), 14);
  Set<Pin> get markers => {const Pin(Point(0, 0)), const Pin(Point(0, 10))};
  @override
  Widget build(BuildContext context) =>
      const AndroidView(viewType: 'plugins.flutter.io/google_maps');
}

void main() {
  test('Web Mercator centres target and projects east at zoom 14', () {
    const rect = Rect.fromLTWH(20, 30, 200, 100);
    expect(
        projectMapMarker(
            latitude: 0,
            longitude: 0,
            targetLatitude: 0,
            targetLongitude: 0,
            zoom: 14,
            rect: rect),
        rect.center);
    final east = projectMapMarker(
        latitude: 0,
        longitude: .01,
        targetLatitude: 0,
        targetLongitude: 0,
        zoom: 14,
        rect: rect);
    expect(
        east.dx - rect.center.dx, closeTo(.01 / 360 * 256 * (1 << 14), 1e-8));
    expect(east.dy, rect.center.dy);
  });
  testWidgets(
      'GoogleMap shape paints only visible pins and records their source',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('map_adapter');
    addTearDown(() => dir.deleteSync(recursive: true));
    final screen = Screen.widget('map', (context) => const GoogleMap());
    final session = RenderSession(
        ScreenCatalog(screens: [screen]), RunConfig(out: dir.path));
    final result = await renderFrame(
        tester,
        session,
        FrameSpec(
            screen: screen,
            state: ScreenState.base,
            dark: false,
            device: const Device('test',
                width: 100,
                height: 100,
                pixelRatio: 1,
                platform: TargetPlatform.android),
            locale: '',
            textScale: 1));
    expect(result.errors, isEmpty);
    final event = result.media.singleWhere((e) => e['kind'] == 'platform_view');
    expect(event['markers'], 1);
    expect(event['marker_source'], 'GoogleMap widget');
    await tester.runAsync(() async {
      final image = await decodeImage(
          File('${dir.path}/${result.file}').readAsBytesSync());
      final rgba = await rgbaOf(image);
      expect(
          rgba.sublist(
              (40 * image.width + 50) * 4, (40 * image.width + 50) * 4 + 3),
          [211, 47, 47]);
      image.dispose();
    });
  });
}
