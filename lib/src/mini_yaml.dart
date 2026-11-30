/// A deliberately small, strict YAML reader for portable screen sets.
library;

import 'dart:convert';

/// Reads block maps/lists, flow scalar lists and scalars with two-space indents.
/// Unsupported YAML syntax throws [FormatException] with its source line.
Object? miniYaml(String source) => _Parser(source).parse();

class _Line {
  _Line(this.indent, this.text, this.number);
  final int indent;
  final String text;
  final int number;
}

Never _bad(int line, String message) =>
    throw FormatException('line $line: $message');

// Split only outside quotes. YAML single quotes escape by doubling.
List<String> _split(String text, String separator, int line) {
  final parts = <String>[];
  String? quote;
  var start = 0;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quote != null) {
      if (c == '\\' && quote == '"') {
        i++;
      } else if (c == quote) {
        if (quote == "'" && i + 1 < text.length && text[i + 1] == "'") {
          i++;
        } else {
          quote = null;
        }
      }
    } else if (c == '"' || c == "'") {
      quote = c;
    } else if (c == separator) {
      if (separator == '#' && i > 0 && text[i - 1] != ' ') continue;
      if (separator == ':' && i + 1 < text.length && text[i + 1] != ' ') {
        continue;
      }
      parts.add(text.substring(start, i));
      start = i + 1;
      if (separator == '#') return parts;
    }
  }
  if (quote != null) _bad(line, 'unterminated quoted scalar');
  parts.add(text.substring(start));
  return parts;
}

Object? _scalar(String raw, int line, {bool flow = true}) {
  final text = raw.trim();
  if (text.isEmpty) _bad(line, 'missing scalar');
  if (text.startsWith('"')) {
    try {
      final value = jsonDecode(text);
      if (value is String) return value;
    } on FormatException {
      _bad(line, 'invalid quoted scalar');
    }
    _bad(line, 'invalid quoted scalar');
  }
  if (text.startsWith("'")) {
    if (!RegExp(r"^'(?:[^']|'')*'$", dotAll: true).hasMatch(text)) {
      _bad(line, 'invalid quoted scalar');
    }
    return text.substring(1, text.length - 1).replaceAll("''", "'");
  }
  if (text.startsWith('[') && flow) {
    if (!text.endsWith(']')) _bad(line, 'unclosed flow list');
    final inside = text.substring(1, text.length - 1).trim();
    if (inside.isEmpty) return <Object?>[];
    return _split(inside, ',', line)
        .map((v) => _scalar(v, line, flow: false))
        .toList();
  }
  if (RegExp(r'''[\[\]{}]|(^|\s)[&*!|>]|:\s|^[-?:](\s|$)|^(---|\.\.\.)$''')
      .hasMatch(text)) {
    _bad(line, 'unsupported YAML syntax');
  }
  if (text == 'true') return true;
  if (text == 'false') return false;
  if (text == 'null' || text == '~') return null;
  if (RegExp(r'^[-+]?\d+$').hasMatch(text)) {
    return int.tryParse(text) ?? _bad(line, 'integer out of range');
  }
  if (RegExp(r'^[-+]?(\d+\.\d*|\.\d+|\d+)([eE][-+]?\d+)?$').hasMatch(text)) {
    final value = double.tryParse(text);
    if (value == null || !value.isFinite) _bad(line, 'invalid number');
    return value;
  }
  return text;
}

class _Parser {
  _Parser(String source) {
    final raw = const LineSplitter().convert(source);
    for (var i = 0; i < raw.length; i++) {
      if (raw[i].contains('\t')) _bad(i + 1, 'tabs are not supported');
      final text = _split(raw[i], '#', i + 1).first.trimRight();
      if (text.trim().isEmpty) continue;
      final indent = text.length - text.trimLeft().length;
      if (indent.isOdd) _bad(i + 1, 'indentation must use two spaces');
      lines.add(_Line(indent, text.trimLeft(), i + 1));
    }
  }
  final lines = <_Line>[];
  int cursor = 0;

  Object? parse() {
    if (lines.isEmpty) return <String, Object?>{};
    if (lines.first.indent != 0) {
      _bad(lines.first.number, 'unexpected indentation');
    }
    final result = block(0);
    if (cursor != lines.length) {
      _bad(lines[cursor].number, 'unexpected indentation');
    }
    return result;
  }

  bool isList(String text) => text == '-' || text.startsWith('- ');

  Object? nested(int indent, int line) {
    if (cursor >= lines.length || lines[cursor].indent < indent) {
      _bad(line, 'missing nested value');
    }
    if (lines[cursor].indent != indent) {
      _bad(lines[cursor].number, 'expected $indent spaces');
    }
    return block(indent);
  }

  void entry(Map<String, Object?> map, String text, int indent, int line) {
    final parts = _split(text, ':', line);
    if (parts.length != 2) _bad(line, 'expected one map key and value');
    final key = _scalar(parts.first, line, flow: false);
    if (key is! String || key.isEmpty) _bad(line, 'map key must be a string');
    if (map.containsKey(key)) _bad(line, 'duplicate key $key');
    map[key] = parts.last.trim().isEmpty
        ? nested(indent + 2, line)
        : _scalar(parts.last, line);
  }

  Object? block(int indent) {
    final list = isList(lines[cursor].text);
    final values = <Object?>[];
    final map = <String, Object?>{};
    while (cursor < lines.length && lines[cursor].indent == indent) {
      final line = lines[cursor++];
      if (isList(line.text) != list) _bad(line.number, 'mixed map and list');
      if (!list) {
        entry(map, line.text, indent, line.number);
        continue;
      }
      final text = line.text.substring(1).trimLeft();
      if (text.isEmpty) {
        values.add(nested(indent + 2, line.number));
      } else if (_split(text, ':', line.number).length > 1) {
        final item = <String, Object?>{};
        entry(item, text, indent + 2, line.number);
        while (cursor < lines.length && lines[cursor].indent == indent + 2) {
          final next = lines[cursor++];
          entry(item, next.text, indent + 2, next.number);
        }
        values.add(item);
      } else {
        values.add(_scalar(text, line.number));
      }
    }
    return list ? values : map;
  }
}
