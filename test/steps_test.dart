import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/steps.dart';
import 'package:screen_catalog/src/select.dart';

void main() {
  test('request steps round trip', () {
    final steps = [
      {
        'tap': {'tooltip': 'Sort beds'}
      },
      {
        'enter_text': {
          'into': {'key': 'name'},
          'text': 'Tomatoes'
        }
      },
      {
        'scroll_by': {'dy': 400}
      },
      {
        'scroll_to': {'text': 'Compost'}
      },
      {'wait': 300},
      {'wait': 'settle'},
      {
        'tap': {
          'at': [120, 300]
        }
      },
      {
        'tap': {
          'fraction': [0.5, 0.9]
        }
      },
      {
        'long_press': {'text': 'Bed 2'}
      },
      {
        'drag': {
          'from': {'text': 'Bed 2'},
          'by': [0, -200]
        }
      },
      {'swipe': 'left'},
      {'back': true},
      {'capture': 'after-sort'},
    ];
    final set = ScreenSet.parse(
        jsonEncode({
          'requests': [
            {
              'id': 'sort-open',
              'screen': 'home',
              'capture': 'each',
              'steps': steps
            }
          ]
        }),
        path: 'set.json');
    expect(set.requests.single.steps.map((s) => s.toJson()).toList(), steps);
    expect(Target.fromJson({'text': 'x', 'index': 2}).toJson(),
        {'text': 'x', 'index': 2});
  });
  test('malformed steps name request, index and key', () {
    for (final entry in <Map<String, Object?>>[
      {'wat': true},
      {
        'tap': {'wat': 'x'}
      },
      {'wait': -1},
      {
        'enter_text': {
          'into': {'key': 'name'},
          'text': 4
        }
      },
      {
        'tap': {
          'fraction': [2, 0]
        }
      },
    ]) {
      expect(
          () => ScreenSet.parse(
              jsonEncode({
                'requests': [
                  {
                    'id': 'bad',
                    'screen': 'home',
                    'steps': [entry]
                  }
                ]
              }),
              path: 'set.json'),
          throwsA(isA<FormatException>().having(
              (e) => e.message,
              'context',
              allOf(contains('bad'), contains('step 1'),
                  contains(entry.keys.first)))));
    }
  });
  test('selectors match ids, sections and tags', () {
    for (final entry in {
      'home': true,
      'ho*': true,
      'h?me': true,
      'settings/*': true,
      'tag:x': true,
      'other/*': false,
      'tag:y': false,
      'nope': false
    }.entries) {
      expect(
          matchesSelector(entry.key,
              id: 'home', section: 'settings', tags: ['x']),
          entry.value,
          reason: entry.key);
    }
  });
}
