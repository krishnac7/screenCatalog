// ignore_for_file: deprecated_member_use
import 'dart:io';
import 'package:flutter/material.dart' hide Step;
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/screen_catalog.dart';
import 'package:screen_catalog/src/render.dart';

void main() {
  late Directory out;
  setUp(() => out = Directory.systemTemp.createTempSync('sc_requests'));
  tearDown(() => out.deleteSync(recursive: true));
  Future<FrameResult> render(WidgetTester tester, List<Step> steps,
      {Widget? child, String capture = 'end'}) {
    final screen = Screen.widget('home', (context) => child ?? const _Counter(),
        steps: steps);
    final catalog = ScreenCatalog(
        screens: [screen],
        emojiFallback: false,
        shell: (child) => MaterialApp(home: child));
    return renderFrame(
        tester,
        RenderSession(catalog, RunConfig(out: out.path)),
        FrameSpec(
            screen: screen,
            state: ScreenState.base,
            dark: false,
            device:
                const Device('small', width: 320, height: 400, pixelRatio: 1),
            locale: '',
            textScale: 1,
            request: ScreenRequest(
                id: 'journey', screen: 'home', capture: capture)));
  }

  testWidgets('tap by text changes frame hash', (tester) async {
    final plain = await render(tester, []);
    final tapped = await render(tester, [const Step.tap(Target.text('add'))]);
    expect(tapped.status, 'ok', reason: '${tapped.errors}');
    expect(tapped.hash, isNot(plain.hash));
    expect(tapped.hash, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(tapped.steps.single['status'], 'ok');
  });
  testWidgets('enter_text shows text', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final r = await render(
        tester, [const Step.enterText(Target.key('name'), 'Tomatoes')],
        child: Scaffold(
            body: TextField(
                key: const ValueKey('name'), controller: controller)));
    expect(r.status, 'ok', reason: '${r.errors}');
    expect(controller.text, 'Tomatoes');
  });
  testWidgets('scroll_by moves a list', (tester) async {
    final controller = ScrollController();
    double offset = 0;
    controller.addListener(() => offset = controller.offset);
    addTearDown(controller.dispose);
    final r = await render(tester, [const Step.scrollBy(400)],
        child: ListView(controller: controller, children: [
          for (var i = 0; i < 40; i++)
            SizedBox(height: 60, child: Text('row $i'))
        ]));
    expect(r.status, 'ok', reason: '${r.errors}');
    expect(offset, greaterThan(0));
  });
  testWidgets('missing target stops steps and still captures', (tester) async {
    final r = await render(tester, [
      const Step.wait(milliseconds: 1),
      const Step.tap(Target.text('Nope')),
      const Step.tap(Target.text('add'))
    ]);
    expect(
        r.errors,
        contains(
            'step 2 (tap text "Nope"): no widget with text "Nope" (0 found)'));
    expect(r.status, 'error');
    expect(r.file, isNotEmpty);
    expect(r.steps.map((s) => s['status']), ['ok', 'failed', 'skipped']);
  });
  testWidgets('long press drag swipe and capture each write a flow',
      (tester) async {
    var presses = 0;
    var distance = 0.0;
    final r = await render(
        tester,
        const [
          Step.longPress(Target.fraction(.5, .5)),
          Step.drag(Target.at(160, 200), 60, 0),
          Step.swipe('left'),
          Step.capture('after gestures'),
        ],
        capture: 'each',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () => presses++,
          onHorizontalDragUpdate: (d) => distance += d.delta.dx,
          child: const ColoredBox(color: Colors.blue),
        ));
    expect(r.errors, isEmpty);
    expect(presses, 1);
    expect(distance, lessThan(0));
    expect(r.steps, hasLength(4));
    for (var i = 0; i < 4; i++) {
      final file =
          'frames/${r.spec.id}__step${(i + 1).toString().padLeft(2, '0')}.png';
      expect(r.steps[i]['file'], file);
      expect(File('${out.path}/$file').lengthSync(), greaterThan(0));
    }
    expect(File('${out.path}/${r.toJson()['strip']}').existsSync(), isTrue);
  });
  testWidgets('back returns from a pushed route and explicit capture writes',
      (tester) async {
    final r = await render(
        tester,
        const [
          Step.tap(Target.text('open')),
          Step.back(),
          Step.capture('returned'),
        ],
        child: Builder(
            builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (c) => Scaffold(
                            appBar: AppBar(title: const Text('detail'))))),
                child: const Text('open'))));
    expect(r.errors, isEmpty);
    expect(r.steps.last['file'], isNotNull);
    expect(r.steps.first['file'], isNull);
  });
  test('requests synthesize screens and validate ids and restrictions', () {
    final catalog = ScreenCatalog(screens: [
      Screen.widget('home', (c) => const SizedBox(),
          steps: [const Step.wait(milliseconds: 1)])
    ]);
    final p = planFrames(
        catalog,
        const RunConfig(requests: [
          {
            'id': 'opened',
            'screen': 'home',
            'theme': 'dark',
            'device': 'tablet',
            'steps': [
              {
                'tap': {'text': 'add'}
              }
            ]
          }
        ]));
    expect(p.problems, isEmpty);
    expect(p.frames, hasLength(1));
    expect(p.frames.single.screen.id, 'opened');
    expect(p.frames.single.screen.steps, hasLength(2));
    expect(p.frames.single.device.id, 'tablet');
    expect(p.frames.single.theme, 'dark');
    expect(
        planFrames(
            catalog,
            const RunConfig(requests: [
              {'id': 'home', 'screen': 'home'}
            ])).problems,
        isNotEmpty);
  });
}

class _Counter extends StatefulWidget {
  const _Counter();
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int count = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
          body: Column(children: [
        Text('$count'),
        TextButton(
            onPressed: () => setState(() => count++), child: const Text('add'))
      ]));
}
