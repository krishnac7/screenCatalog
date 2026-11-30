// The Material library moved to package:material_ui after Flutter 3.47 and
// this import is deprecated there. It is kept so the file also builds on the
// older Flutter versions this package supports.
// ignore_for_file: deprecated_member_use
// Renders a small catalog in this test process and checks what was written.
// The catalog includes a screen that throws: it must be reported, not hidden.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';
import 'package:screen_catalog/src/png.dart';

final Directory _out = Directory.systemTemp.createTempSync('sc_render');
int _setUps = 0;

class _App extends StatelessWidget {
  const _App();

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        routes: {
          '/': (context) =>
              const Scaffold(body: Center(child: Text('Home 🍅'))),
          '/second': (context) => Scaffold(
                appBar: AppBar(title: const Text('Second')),
                body:
                    Text('scale ${MediaQuery.textScalerOf(context).scale(10)}'),
              ),
        },
      );
}

final catalog = ScreenCatalog(
  app: () => const _App(),
  shell: (child) => MaterialApp(home: child),
  setUp: () async => _setUps++,
  screens: [
    const Screen.route('home', '/', captions: {'': 'Caption'}),
    const Screen.route('second', '/second'),
    const Screen.route('missing', '/nowhere'),
    Screen.widget('throws', (context) => throw StateError('screen exploded')),
    Screen.widget(
      'overflow',
      (context) => const Scaffold(
        body: Row(children: [SizedBox(width: 900, height: 10)]),
      ),
    ),
    Screen.widget(
      'tapped',
      (context) => const _Counter(),
      act: (tester) async {
        await tester.tap(find.text('add'));
        await tester.pump();
        expect(find.text('count 1'), findsOneWidget);
      },
    ),
  ],
  states: [
    ScreenState.base,
    ScreenState('banner',
        wrap: (child) => Banner(
            message: 'S',
            location: BannerLocation.topEnd,
            textDirection: TextDirection.ltr,
            child: child)),
  ],
);

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int n = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(
          children: [
            Text('count $n'),
            TextButton(
                onPressed: () => setState(() => n++), child: const Text('add')),
          ],
        ),
      );
}

void main() {
  tearDownAll(() {
    expect(File('${_out.path}/.screen_catalog.lock').existsSync(), isFalse);
    _out.deleteSync(recursive: true);
  });

  runScreenCatalog(
    catalog,
    config: RunConfig(
      out: _out.path,
      themes: const ['light', 'dark'],
      devices: const ['phone-small'],
      frame: true,
      store: const ['ios'],
      packageName: 'fixture',
    ),
  );

  group('what the run wrote', () {
    late Map<String, Object?> manifest;
    late Map<String, Map<String, Object?>> frames;

    setUpAll(() {
      manifest =
          (jsonDecode(File('${_out.path}/manifest.json').readAsStringSync())
                  as Map)
              .cast<String, Object?>();
      frames = {
        for (final f
            in (manifest['frames']! as List).cast<Map<String, Object?>>())
          '${f['id']}': f,
      };
    });

    test('every planned frame is in the manifest', () {
      final totals = manifest['totals']! as Map;
      // 6 screens x 2 themes on phone-small, plus 6 store frames on phone.
      expect(totals['planned'], 18);
      expect(frames.length, 18);
      expect(manifest['schema'], 1);
      final timing = manifest['timing']! as Map;
      expect(timing['tool_ms'], 0);
      expect(timing['boot_ms'], 0);
      expect(timing['frames_ms'],
          frames.values.fold<int>(0, (sum, f) => sum + (f['ms']! as int)));
      expect(timing['sheet_ms'], greaterThan(0));
      expect(
          timing['wall_ms'], greaterThanOrEqualTo(timing['frames_ms'] as int));
      expect(manifest['contact_sheet'], 'contact_sheet.png');
      expect(File('${_out.path}/contact_sheet.png').lengthSync(),
          greaterThan(1000));
      expect(_setUps, 18);
    });

    test('a good frame has a picture at device pixels', () {
      final f = frames['home__default__light__phone-small']!;
      expect(f['status'], 'ok');
      expect(f['errors'], isEmpty);
      expect(f['pixels'], '750x1334');
      final header =
          readPngHeader(File('${_out.path}/${f['file']}').readAsBytesSync());
      expect((header.width, header.height), (750, 1334));
      expect(f['landed_on'], '/');
      // Framed copy: 14 logical pixels of bezel each side at 2x.
      final framed =
          readPngHeader(File('${_out.path}/${f['framed']}').readAsBytesSync());
      expect((framed.width, framed.height), (750 + 56, 1334 + 56));
    });

    test('light and dark differ', () {
      final light =
          File('${_out.path}/frames/home__default__light__phone-small.png')
              .readAsBytesSync();
      final dark =
          File('${_out.path}/frames/home__default__dark__phone-small.png')
              .readAsBytesSync();
      expect(light, isNot(equals(dark)));
    });

    test('a screen that throws is reported as an error with its message', () {
      final f = frames['throws__default__light__phone-small']!;
      expect(f['status'], 'error');
      expect((f['errors']! as List).join('\n'), contains('screen exploded'));
      expect((manifest['totals']! as Map)['errors'], greaterThanOrEqualTo(2));
    });

    test('a route the app does not have is an error', () {
      final f = frames['missing__default__light__phone-small']!;
      expect(f['status'], 'error');
    });

    test('layout overflow is a warning, not an error', () {
      final f = frames['overflow__default__light__phone-small']!;
      expect(f['status'], 'ok');
      expect((f['warnings']! as List).join('\n'), contains('overflowed'));
    });

    test('act runs before capture and named routes open', () {
      expect(frames['tapped__default__light__phone-small']!['status'], 'ok');
      expect(frames['second__default__dark__phone-small']!['landed_on'],
          '/second');
    });

    test('store images have the exact store size and no alpha channel', () {
      final f = frames['home__default__light__phone__en-US']!;
      final store =
          ((f['store']! as List).single as Map).cast<String, Object?>();
      expect(store['target'], 'ios-phone');
      expect(store['captioned'], isTrue);
      expect(store['file'],
          'store/fastlane/screenshots/en-US/01_home_ios-phone.png');
      final header = readPngHeader(
          File('${_out.path}/${store['file']}').readAsBytesSync());
      expect((header.width, header.height, header.colorType), (1206, 2622, 2));
      // A screen without a caption is written unframed at the same size.
      final plain =
          ((frames['second__default__light__phone__en-US']!['store']! as List)
              .single as Map);
      final plainHeader = readPngHeader(
          File('${_out.path}/${plain['file']}').readAsBytesSync());
      expect((plainHeader.width, plainHeader.height, plainHeader.colorType),
          (1206, 2622, 2));
      expect(plain['captioned'], isFalse);
    });
  });

  group('planFrames', () {
    test('fails closed with a reason', () {
      const none = ScreenCatalog(screens: []);
      expect(planFrames(none, const RunConfig()).problems,
          ['the catalog has no screens']);
      expect(
        planFrames(catalog, const RunConfig(screens: ['nope'])).problems.single,
        contains('unknown screen "nope"'),
      );
      expect(
        planFrames(catalog, const RunConfig(devices: ['fridge']))
            .problems
            .single,
        contains('unknown device "fridge"'),
      );
      expect(
        planFrames(catalog, const RunConfig(states: ['zzz'])).problems.single,
        contains('unknown state "zzz"'),
      );
      const noApp = ScreenCatalog(screens: [Screen.route('home', '/')]);
      expect(planFrames(noApp, const RunConfig()).problems.single,
          contains('no `app:` builder'));
      const twice = ScreenCatalog(screens: [
        Screen.route('a', '/'),
        Screen.route('a', '/b'),
        Screen.route('Bad Id', '/c')
      ]);
      expect(planFrames(twice, const RunConfig()).problems.length, 5);
    });

    test('expands states, locales and scales, and ids stay unique', () {
      final plan = planFrames(
        catalog,
        const RunConfig(
            screens: ['home'],
            states: ['all'],
            locales: ['en-US', 'de'],
            textScales: [1, 1.3]),
      );
      expect(plan.problems, isEmpty);
      expect(plan.frames.length, 2 * 2 * 2 * 2);
      expect(plan.frames.map((f) => f.id).toSet().length, plan.frames.length);
      expect(plan.frames.map((f) => f.id),
          contains('home__banner__dark__phone__de__x1.30'));
    });
  });
}
