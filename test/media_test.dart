import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';
import 'package:screen_catalog/src/compose.dart';
import 'package:screen_catalog/src/cli.dart';
import 'package:screen_catalog/src/media/http.dart';
import 'package:screen_catalog/src/media/placeholder.dart';
import 'package:screen_catalog/src/png.dart';
import 'package:screen_catalog/src/render.dart';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('media_test');
    PaintingBinding.instance.imageCache.clear();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<FrameResult> frame(WidgetTester tester, Widget child,
      {CatalogMedia media = const CatalogMedia(),
      String images = 'auto',
      TargetPlatform platform = TargetPlatform.android,
      Map<String, String>? environment}) async {
    final screen = Screen.widget('media', (context) => child);
    final session = RenderSession(
        ScreenCatalog(screens: [screen], media: media),
        RunConfig(
            out: dir.path, images: images, imageCache: '${dir.path}/cache'),
        environment: environment);
    final result = await renderFrame(
        tester,
        session,
        FrameSpec(
            screen: screen,
            state: ScreenState.base,
            dark: false,
            device: Device('test',
                width: 100, height: 100, pixelRatio: 1, platform: platform),
            locale: '',
            textScale: 1));
    expect(result.errors, isEmpty);
    return result;
  }

  Future<List<int>> pixel(
      WidgetTester tester, FrameResult r, int x, int y) async {
    return (await tester.runAsync(() async {
      final image =
          await decodeImage(File('${dir.path}/${r.file}').readAsBytesSync());
      final rgba = await rgbaOf(image);
      final p = rgba.sublist(
          (y * image.width + x) * 4, (y * image.width + x) * 4 + 4);
      image.dispose();
      return p;
    }))!;
  }

  File solid(int r, int g, int b) => File('${dir.path}/solid.png')
    ..writeAsBytesSync(encodeOpaquePng(
        Uint8List.fromList(List.generate(16, (i) => [r, g, b, 255][i % 4])),
        2,
        2));

  test('placeholderPng is deterministic and sized from the URL', () {
    for (final entry in {
      '': (512, 512),
      '/200/300': (200, 300),
      '?w=80&h=40': (80, 40),
      '/640x360': (640, 360)
    }.entries) {
      final uri = Uri.parse('https://example.com${entry.key}');
      final png = placeholderPng(uri);
      expect(png, placeholderPng(uri));
      final h = readPngHeader(png);
      expect((h.width, h.height), entry.value);
    }
  });
  testWidgets('Image.network paints a generated placeholder', (tester) async {
    final r = await frame(tester,
        Image.network('https://example.com/image.png', fit: BoxFit.fill));
    expect(r.media.any((e) => e['how'] == 'placeholder'), isTrue);
    expect(await pixel(tester, r, 50, 50), isNot([255, 255, 255, 255]));
  });
  testWidgets('an ImageFixture wins over the placeholder', (tester) async {
    final r = await frame(
        tester, Image.network('https://example.com/red.png', fit: BoxFit.fill),
        media: CatalogMedia(images: [
          ImageFixture('https://example.com/*', solid(255, 0, 0).path)
        ]));
    expect(await pixel(tester, r, 50, 50), [255, 0, 0, 255]);
    expect(r.media.single['how'], 'fixture');
  });
  testWidgets(
      'NetworkImage in a BoxDecoration and precacheImage both decode before capture',
      (tester) async {
    final r = await frame(tester, Builder(builder: (context) {
      precacheImage(
          const NetworkImage('https://example.com/precache.png'), context);
      return const DecoratedBox(
          decoration: BoxDecoration(
              image: DecorationImage(
                  image: NetworkImage('https://example.com/decoration.png'),
                  fit: BoxFit.fill)));
    }));
    expect(r.media.length, 2);
    expect(r.warnings, isEmpty);
    expect(await pixel(tester, r, 50, 50), isNot([255, 255, 255, 255]));
  });
  test('a JSON API URL still gets 400', () async {
    final session =
        RenderSession(const ScreenCatalog(screens: []), const RunConfig());
    final client = CatalogHttpOverrides(session).createHttpClient(null);
    for (final url in [
      'https://api.example.com/v1/items',
      'https://example.com/data.json'
    ]) {
      expect((await (await client.getUrl(Uri.parse(url))).close()).statusCode,
          400);
    }
  });
  testWidgets('--images fetch reads through a disk cache', (tester) async {
    var hits = 0;
    final bytes = solid(0, 0, 255).readAsBytesSync();
    final server = (await tester.runAsync(() async {
      final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      s.listen((request) {
        hits++;
        request.response.headers.contentType = ContentType('image', 'png');
        request.response.add(bytes);
        request.response.close();
      });
      return s;
    }))!;
    final url = 'http://127.0.0.1:${server.port}/blue.png';
    try {
      final a = await frame(tester, Image.network(url),
          images: 'fetch', environment: {});
      expect(a.media.single['how'], 'fetched');
      expect(await pixel(tester, a, 50, 50), [0, 0, 255, 255]);
      expect(a.warnings, isEmpty);
      PaintingBinding.instance.imageCache.clear();
      final b = await frame(tester, Image.network(url),
          images: 'fetch', environment: {});
      expect(b.media.single['how'], 'cache');
      expect(hits, 1);
      final c = await frame(tester, Image.network('$url?ci'),
          images: 'fetch', environment: {'CI': 'true'});
      expect(c.media.single['how'], 'placeholder');
      expect(hits, 1);
      final api = await frame(tester,
          Image.network('http://127.0.0.1:${server.port}/api/image.png'),
          images: 'fetch', environment: {});
      expect(api.media, isNotEmpty);
      expect(api.media.every((e) => e['how'] == 'refused'), isTrue);
      expect(hits, 1);
    } finally {
      await tester.runAsync(() => server.close(force: true));
    }
  });
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
        '${platform == TargetPlatform.android ? 'an Android platform view' : 'a UiKitView'} is replaced under widgets above it',
        (tester) async {
      final r = await frame(
          tester,
          Stack(children: [
            Positioned.fill(
                child: platform == TargetPlatform.android
                    ? const AndroidView(viewType: 'demo/thing')
                    : const UiKitView(viewType: 'demo/thing')),
            const Positioned(
                left: 0,
                top: 0,
                width: 20,
                height: 20,
                child: ColoredBox(color: Colors.red)),
          ]),
          platform: platform);
      expect(r.media.single['how'], 'stand-in');
      expect(await pixel(tester, r, 10, 10), [244, 67, 54, 255]);
      expect(await pixel(tester, r, 80, 85), [233, 235, 238, 255]);
    });
  }
  testWidgets('a PlatformViewStandIn image is painted cover-fit',
      (tester) async {
    final r = await frame(tester, const AndroidView(viewType: 'demo/image'),
        media: CatalogMedia(platformViews: [
          PlatformViewStandIn(image: solid(255, 0, 0).path, label: '')
        ]));
    expect(r.media.single['how'], 'stand-in-image');
    expect(await pixel(tester, r, 50, 50), [255, 0, 0, 255]);
  });
  testWidgets('a map view type gets the generated map and the stand-in warning',
      (tester) async {
    final r = await frame(
        tester, const AndroidView(viewType: 'plugins.flutter.io/google_maps'));
    expect(r.media.single['how'], 'stand-in-map');
    expect(r.warnings, contains('1 platform view(s) drawn as stand-ins'));
  });
  testWidgets('images off restores the old behaviour', (tester) async {
    final r = await frame(tester, Image.network('https://example.com/off.png'),
        images: 'off');
    expect(r.warnings.join('\n'), contains('HTTP request failed'));
  });
  test('image options round trip and reject invalid CLI modes', () {
    final config =
        configFrom(parseArgs(['--images', 'fetch', '--image-cache', 'custom']));
    expect(config.images, 'fetch');
    expect(RunConfig.fromJson(config.toJson()).imageCache, 'custom');
    expect(() => configFrom(parseArgs(['--images', 'maybe'])),
        throwsFormatException);
  });
  test(
      'HTTP methods, fixtures, exclusions, tiles, SVG and avatars are classified',
      () async {
    final session =
        RenderSession(const ScreenCatalog(screens: []), const RunConfig());
    final client = CatalogHttpOverrides(session).createHttpClient(null);
    for (final entry in {
      '/avatar/7': 'placeholder-avatar',
      '/7/12/22.png': 'placeholder-tile',
      '/image.svg': 'placeholder',
      '/api/image.png': 'refused',
      '/font.woff2': 'refused',
      '/unknown.xyz': 'refused',
    }.entries) {
      final response = await (await client
              .getUrl(Uri.parse('https://example.com${entry.key}')))
          .close();
      expect(session.mediaEvents.last.how, entry.value);
      expect(response.statusCode, entry.value == 'refused' ? 400 : 200);
    }
    final head =
        await (await client.headUrl(Uri.parse('https://example.com/x.png')))
            .close();
    expect(head.contentLength, greaterThan(0));
    expect(await head.expand((v) => v).toList(), isEmpty);
    expect(
        (await (await client.openUrl(
                    'POST', Uri.parse('https://example.com/x.png')))
                .close())
            .statusCode,
        400);
  });
  testWidgets('a missing fixture names its pattern and file as a frame error',
      (tester) async {
    final screen = Screen.widget('missing-fixture',
        (context) => Image.network('https://example.com/missing.png'));
    final session = RenderSession(
        ScreenCatalog(
            screens: [screen],
            media: const CatalogMedia(
                images: [ImageFixture('*/missing.png', 'no-such-image.png')])),
        RunConfig(out: dir.path));
    final r = await renderFrame(
        tester,
        session,
        FrameSpec(
            screen: screen,
            state: ScreenState.base,
            dark: false,
            device: const Device('small', width: 40, height: 40, pixelRatio: 1),
            locale: '',
            textScale: 1));
    expect(
        r.errors.join(), contains('*/missing.png: missing no-such-image.png'));
  });
  testWidgets('a repeated network image retains provenance on each frame',
      (tester) async {
    final screen = Screen.widget('repeat',
        (context) => Image.network('https://example.com/repeated.png'));
    final session = RenderSession(
        ScreenCatalog(screens: [screen]), RunConfig(out: dir.path));
    final spec = FrameSpec(
        screen: screen,
        state: ScreenState.base,
        dark: false,
        device: const Device('small', width: 40, height: 40, pixelRatio: 1),
        locale: '',
        textScale: 1);
    final first = await renderFrame(tester, session, spec);
    final second = await renderFrame(tester, session, spec);
    expect(first.media, isNotEmpty);
    expect(second.media, first.media);
  });
}
