/// Portable screen requests and interaction descriptions.
library;

import 'dart:convert';
import 'mini_yaml.dart';

Map<String, Object?> _map(Object? value, String key) {
  if (value is! Map || value.keys.any((k) => k is! String)) {
    throw FormatException('$key must be an object');
  }
  return value.cast<String, Object?>();
}

void _keys(Map<String, Object?> map, List<String> allowed) {
  for (final key in map.keys) {
    if (!allowed.contains(key)) throw FormatException('unknown key $key');
  }
}

String _string(Object? value, String key) {
  if (value is! String) throw FormatException('$key must be a string');
  return value;
}

double _number(Object? value, String key) {
  if (value is! num || !value.isFinite) {
    throw FormatException('$key must be a finite number');
  }
  return value.toDouble();
}

List<double> _pair(Object? value, String key) {
  if (value is! List || value.length != 2) {
    throw FormatException('$key needs two numbers');
  }
  return value.map((v) => _number(v, key)).toList();
}

/// A finder or a position in logical screen coordinates.
class Target {
  const Target._(this.kind, this.value, this.index)
      : x = null,
        y = null;

  /// Finds exact text.
  const Target.text(String text, {int index = 0}) : this._('text', text, index);

  /// Finds text containing a substring.
  const Target.textContaining(String text, {int index = 0})
      : this._('text_containing', text, index);

  /// Finds a string ValueKey.
  const Target.key(String key, {int index = 0}) : this._('key', key, index);

  /// Finds a semantics label.
  const Target.label(String label, {int index = 0})
      : this._('label', label, index);

  /// Finds a tooltip.
  const Target.tooltip(String message, {int index = 0})
      : this._('tooltip', message, index);

  /// Finds a widget by its runtime type name.
  const Target.type(String name, {int index = 0}) : this._('type', name, index);

  /// Uses logical pixels from the screen's top left.
  const Target.at(this.x, this.y)
      : kind = 'at',
        value = null,
        index = 0;

  /// Uses fractions of screen width and height.
  const Target.fraction(double fx, double fy)
      : kind = 'fraction',
        value = null,
        index = 0,
        x = fx,
        y = fy;

  /// Finder kind.
  final String kind;

  /// Finder text, when applicable.
  final String? value;

  /// Zero-based match index.
  final int index;

  /// Horizontal position for coordinate targets.
  final double? x;

  /// Vertical position for coordinate targets.
  final double? y;

  /// Parses a target, rejecting unknown keys and invalid coordinates.
  factory Target.fromJson(Object? json) {
    final j = _map(json, 'target');
    _keys(j, [
      'text',
      'text_containing',
      'key',
      'label',
      'tooltip',
      'type',
      'at',
      'fraction',
      'index'
    ]);
    final kinds = j.keys.where((k) => k != 'index').toList();
    if (kinds.length != 1) {
      throw const FormatException('target needs one finder key');
    }
    final kind = kinds.single;
    final index = j['index'] ?? 0;
    if (index is! int || index < 0) {
      throw const FormatException('index must be a nonnegative integer');
    }
    if (kind == 'at' || kind == 'fraction') {
      if (j.containsKey('index')) {
        throw FormatException('$kind cannot have index');
      }
      final p = _pair(j[kind], kind);
      if (kind == 'fraction' && p.any((v) => v < 0 || v > 1)) {
        throw const FormatException('fraction must be between 0 and 1');
      }
      return kind == 'at' ? Target.at(p[0], p[1]) : Target.fraction(p[0], p[1]);
    }
    return Target._(kind, _string(j[kind], kind), index);
  }

  /// Portable JSON representation.
  Map<String, Object?> toJson() => {
        kind: value ?? [x, y],
        if (index != 0) 'index': index
      };

  /// Human-readable target used in diagnostics.
  String describe() => value == null
      ? '$kind [$x, $y]'
      : '$kind "$value"${index == 0 ? '' : ' index $index'}';
}

/// One action in a screen journey.
class Step {
  const Step._(this.kind,
      {this.target, this.text, this.dx = 0, this.dy = 0, this.milliseconds});

  /// Taps a target.
  const Step.tap(Target target) : this._('tap', target: target);

  /// Holds a target.
  const Step.longPress(Target target) : this._('long_press', target: target);

  /// Replaces text in an editable target.
  const Step.enterText(Target into, String text)
      : this._('enter_text', target: into, text: text);

  /// Scrolls until a target is visible.
  const Step.scrollTo(Target target) : this._('scroll_to', target: target);

  /// Scrolls content by logical pixels.
  const Step.scrollBy(double dy, {double dx = 0, Target? within})
      : this._('scroll_by', dy: dy, dx: dx, target: within);

  /// Drags from a target by a logical offset.
  const Step.drag(Target from, double dx, double dy)
      : this._('drag', target: from, dx: dx, dy: dy);

  /// Swipes left, right, up or down from the centre.
  const Step.swipe(String direction) : this._('swipe', text: direction);

  /// Waits a duration, or settles when no duration is supplied.
  const Step.wait({int? milliseconds})
      : this._('wait', milliseconds: milliseconds);

  /// Goes back in the navigator.
  const Step.back() : this._('back');

  /// Writes a named intermediate picture.
  const Step.capture(String name) : this._('capture', text: name);

  /// Action name.
  final String kind;

  /// Target, when required.
  final Target? target;

  /// Text, direction or capture name.
  final String? text;

  /// Horizontal drag distance.
  final double dx;

  /// Vertical drag distance.
  final double dy;

  /// Explicit wait duration, or null to settle.
  final int? milliseconds;

  /// Parses a single action.
  factory Step.fromJson(Object? json) {
    final j = _map(json, 'step');
    if (j.length != 1) {
      throw FormatException('step needs one key: ${j.keys.join(', ')}');
    }
    final k = j.keys.single;
    final v = j[k];
    switch (k) {
      case 'tap':
        return Step.tap(Target.fromJson(v));
      case 'long_press':
        return Step.longPress(Target.fromJson(v));
      case 'scroll_to':
        return Step.scrollTo(Target.fromJson(v));
      case 'enter_text':
        final m = _map(v, k);
        _keys(m, ['into', 'text']);
        return Step.enterText(
            Target.fromJson(m['into']), _string(m['text'], 'text'));
      case 'scroll_by':
        final m = _map(v, k);
        _keys(m, ['dx', 'dy', 'within']);
        return Step.scrollBy(_number(m['dy'], 'dy'),
            dx: _number(m['dx'] ?? 0, 'dx'),
            within:
                m.containsKey('within') ? Target.fromJson(m['within']) : null);
      case 'drag':
        final m = _map(v, k);
        _keys(m, ['from', 'by']);
        final p = _pair(m['by'], 'by');
        return Step.drag(Target.fromJson(m['from']), p[0], p[1]);
      case 'swipe':
        if (!['left', 'right', 'up', 'down'].contains(v)) {
          throw const FormatException('swipe needs left, right, up or down');
        }
        return Step.swipe(v as String);
      case 'wait':
        if (v == 'settle') return const Step.wait();
        if (v is! int || v < 0) {
          throw const FormatException(
              'wait needs nonnegative milliseconds or settle');
        }
        return Step.wait(milliseconds: v);
      case 'back':
        if (v != true) throw const FormatException('back must be true');
        return const Step.back();
      case 'capture':
        final name = _string(v, k);
        if (!RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(name)) {
          throw const FormatException('capture needs a file-safe name');
        }
        return Step.capture(name);
      default:
        throw FormatException('unknown key $k');
    }
  }

  /// Portable JSON representation.
  Map<String, Object?> toJson() => {
        kind: switch (kind) {
          'tap' || 'long_press' || 'scroll_to' => target!.toJson(),
          'enter_text' => {'into': target!.toJson(), 'text': text},
          'scroll_by' => {
              'dy': dy,
              if (dx != 0) 'dx': dx,
              if (target != null) 'within': target!.toJson()
            },
          'drag' => {
              'from': target!.toJson(),
              'by': [dx, dy]
            },
          'wait' => milliseconds ?? 'settle',
          'back' => true,
          _ => text,
        }
      };

  /// Human-readable action used in diagnostics.
  String describe() =>
      '${kind.replaceAll('_', ' ')}${target == null ? (text == null ? '' : ' "$text"') : ' ${target!.describe()}'}';
}

/// A named journey starting from a catalog screen.
class ScreenRequest {
  /// Creates a request, with optional frame dimension overrides.
  const ScreenRequest(
      {required this.id,
      required this.screen,
      this.steps = const [],
      this.capture = 'end',
      this.theme,
      this.state,
      this.device,
      this.locale});

  /// Unique file-safe request id.
  final String id;

  /// Base screen id.
  final String screen;

  /// Actions appended to the base screen's actions.
  final List<Step> steps;

  /// Capture policy: end or each.
  final String capture;

  /// Optional theme override.
  final String? theme;

  /// Optional state override.
  final String? state;

  /// Optional device override.
  final String? device;

  /// Optional locale override.
  final String? locale;

  /// Parses a request, adding request and step context to errors.
  factory ScreenRequest.fromJson(Object? json) {
    final j = _map(json, 'request');
    final id = _string(j['id'], 'request id');
    try {
      _keys(j, [
        'id',
        'screen',
        'steps',
        'capture',
        'theme',
        'state',
        'device',
        'locale'
      ]);
      final capture = j['capture'] ?? 'end';
      if (capture != 'end' && capture != 'each') {
        throw const FormatException('capture must be end or each');
      }
      final raw = j['steps'] ?? const [];
      if (raw is! List) throw const FormatException('steps must be a list');
      final steps = <Step>[];
      for (var i = 0; i < raw.length; i++) {
        try {
          steps.add(Step.fromJson(raw[i]));
        } on FormatException catch (e) {
          final key = raw[i] is Map ? (raw[i] as Map).keys.join(', ') : 'step';
          throw FormatException('step ${i + 1} ($key): ${e.message}');
        }
      }
      String? optional(String key) =>
          j.containsKey(key) ? _string(j[key], key) : null;
      return ScreenRequest(
          id: id,
          screen: _string(j['screen'], 'screen'),
          steps: steps,
          capture: capture as String,
          theme: optional('theme'),
          state: optional('state'),
          device: optional('device'),
          locale: optional('locale'));
    } on FormatException catch (e) {
      throw FormatException('request "$id": ${e.message}');
    }
  }

  /// Portable JSON representation.
  Map<String, Object?> toJson() => {
        'id': id,
        'screen': screen,
        'steps': [for (final s in steps) s.toJson()],
        'capture': capture,
        if (theme != null) 'theme': theme,
        if (state != null) 'state': state,
        if (device != null) 'device': device,
        if (locale != null) 'locale': locale
      };
}

/// Selection and journeys read from a set file.
class ScreenSet {
  /// Creates a selection.
  const ScreenSet(
      {this.screens = const [],
      this.changedSince,
      this.requests = const [],
      this.themes = const [],
      this.states = const [],
      this.devices = const [],
      this.locales = const []});

  /// Screen selectors.
  final List<String> screens;

  /// Git base for changed-screen selection.
  final String? changedSince;

  /// Named journeys.
  final List<ScreenRequest> requests;

  /// Theme selection.
  final List<String> themes;

  /// State selection.
  final List<String> states;

  /// Device selection.
  final List<String> devices;

  /// Locale selection.
  final List<String> locales;

  /// Parses a JSON or YAML set; [path] is included in validation errors.
  static ScreenSet parse(String text, {required String path}) {
    try {
      final yaml = path.toLowerCase().endsWith('.yaml') ||
          path.toLowerCase().endsWith('.yml');
      final j = _map(yaml ? miniYaml(text) : jsonDecode(text), 'set');
      _keys(j, [
        'screens',
        'changed_since',
        'requests',
        'themes',
        'states',
        'devices',
        'locales'
      ]);
      List<String> strings(String key) {
        final v = j[key] ?? const [];
        if (v is! List) throw FormatException('$key must be a list');
        return v.map((e) => _string(e, key)).toList();
      }

      final requests = j['requests'] ?? const [];
      if (requests is! List) {
        throw const FormatException('requests must be a list');
      }
      return ScreenSet(
          screens: strings('screens'),
          themes: strings('themes'),
          states: strings('states'),
          devices: strings('devices'),
          locales: strings('locales'),
          changedSince: j.containsKey('changed_since')
              ? _string(j['changed_since'], 'changed_since')
              : null,
          requests: requests.map(ScreenRequest.fromJson).toList());
    } on FormatException catch (e) {
      throw FormatException('$path: ${e.message}');
    }
  }
}
