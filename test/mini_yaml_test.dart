import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/mini_yaml.dart';
import 'package:screen_catalog/src/steps.dart';

void main() {
  test('block maps and lists, flow scalar lists and nested request maps', () {
    expect(miniYaml('''screens: [home, "settings/*"]
requests:
  - id: opened
    screen: home
    steps:
      - tap:
          text: Hello
      - wait: 300
'''), {
      'screens': ['home', 'settings/*'],
      'requests': [
        {
          'id': 'opened',
          'screen': 'home',
          'steps': [
            {
              'tap': {'text': 'Hello'}
            },
            {'wait': 300}
          ]
        }
      ]
    });
  });
  test('quoted and plain scalars, numeric values, booleans and comments', () {
    expect(miniYaml('''plain: hello world # ignored
quoted: "a # b: c"
single: 'it''s fine'
values: [1, -2, 3.5, true, false, "a,b"] # comment
'''), {
      'plain': 'hello world',
      'quoted': 'a # b: c',
      'single': "it's fine",
      'values': [1, -2, 3.5, true, false, 'a,b']
    });
  });
  for (final bad in [
    'a:\n\tb: x',
    'a: &anchor hi',
    'a: |\n  hi',
    'a:\n   b: x',
    'a: {b: c}',
    'a: [one, [two]]',
    'a: x\na: y'
  ]) {
    test('rejects unsupported YAML $bad with line number', () {
      expect(
          () => miniYaml(bad),
          throwsA(isA<FormatException>()
              .having((e) => e.message, 'message', contains('line '))));
    });
  }
  for (final extension in ['yaml', 'yml']) {
    test('ScreenSet parses .$extension and preserves step validation context',
        () {
      final set = ScreenSet.parse('''themes: [light]
requests:
  - id: opened
    screen: home
    capture: each
    steps:
      - tap:
          tooltip: Sort beds
''', path: 'set.$extension');
      expect(set.requests.single.steps.single.target!.value, 'Sort beds');
      expect(set.requests.single.capture, 'each');
      expect(
          () => ScreenSet.parse('''requests:
  - id: bad
    screen: home
    steps:
      - nope: true
''', path: 'set.$extension'),
          throwsA(isA<FormatException>().having((e) => e.message, 'message',
              contains('request "bad": step 1 (nope)'))));
    });
  }
}
