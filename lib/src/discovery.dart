/// Finds an app's entry widget and routes by reading its source, and writes a
/// starter catalog. Pure Dart, no analyzer: it reads text, so it is a best
/// effort that the developer can correct in the generated file.
library;

import 'dart:io';

/// What a scan of `lib/` found.
class Discovery {
  /// Expression passed to `runApp(...)`, or empty.
  String appExpression = '';

  /// File holding `runApp`, relative to the app root.
  String appFile = '';

  /// Whether `main()` does work before `runApp` (plugin setup and the like).
  bool mainHasSetup = false;

  /// Literal route locations without parameters.
  final List<String> routes = [];

  /// Routes with parameters, listed for the developer to fill in.
  final List<String> parameterised = [];

  /// Where routes were found: `go_router`, `routes map`, `onGenerateRoute`.
  final Set<String> routeSources = {};

  /// Whether the app appears to use Material widgets.
  bool usesMaterial = false;

  /// Import the app itself uses for Material widgets. Newer Flutter versions
  /// take them from `package:material_ui`.
  String materialImport = 'package:flutter/material.dart';

  /// Package name from `pubspec.yaml`.
  String packageName = '';

  /// Import lines of the file that holds `runApp`, rewritten as package
  /// imports, so the copied expression resolves in the catalog.
  final List<String> appImports = [];

  /// Names in [appExpression] that look like local variables of `main()`.
  final List<String> localNames = [];

  /// Notes shown to the developer after a scan.
  final List<String> notes = [];
}

/// Reads `name:` from a pubspec.
String readPackageName(String pubspec) =>
    RegExp(r'^name:\s*([A-Za-z0-9_]+)', multiLine: true)
        .firstMatch(pubspec)
        ?.group(1) ??
    '';

/// Removes comments and blanks out string contents is not needed here; this
/// only strips comments so that commented-out code is not discovered.
String stripComments(String source) {
  final out = StringBuffer();
  var i = 0;
  String? quote;
  while (i < source.length) {
    final c = source[i];
    final next = i + 1 < source.length ? source[i + 1] : '';
    if (quote != null) {
      out.write(c);
      if (c == r'\' && next.isNotEmpty) {
        out.write(next);
        i += 2;
        continue;
      }
      if (c == quote) quote = null;
      i++;
    } else if (c == '/' && next == '/') {
      while (i < source.length && source[i] != '\n') {
        i++;
      }
    } else if (c == '/' && next == '*') {
      final end = source.indexOf('*/', i + 2);
      i = end < 0 ? source.length : end + 2;
    } else {
      if (c == "'" || c == '"') quote = c;
      out.write(c);
      i++;
    }
  }
  return out.toString();
}

/// Index of the bracket that closes the one at [open], or -1.
int matchBracket(String s, int open) {
  const pairs = {'(': ')', '[': ']', '{': '}'};
  final stack = <String>[];
  String? quote;
  for (var i = open; i < s.length; i++) {
    final c = s[i];
    if (quote != null) {
      if (c == r'\') {
        i++;
      } else if (c == quote) {
        quote = null;
      }
      continue;
    }
    if (c == "'" || c == '"') {
      quote = c;
    } else if (pairs.containsKey(c)) {
      stack.add(pairs[c]!);
    } else if (stack.isNotEmpty && c == stack.last) {
      stack.removeLast();
      if (stack.isEmpty) return i;
    }
  }
  return -1;
}

String _join(String parent, String path) {
  if (path.startsWith('/')) return path;
  if (parent.isEmpty || parent == '/') return '/$path';
  return '$parent/$path';
}

final RegExp _pathArg = RegExp(r'''\bpath:\s*(['"])([^'"]*)\1''');

/// Full locations of every `GoRoute(path: '...')` in [source], with nested
/// routes joined to their parents.
List<String> findGoRoutes(String source) {
  final spans = <({int start, int end})>[];
  for (final m in RegExp(r'\bGoRoute\s*\(').allMatches(source)) {
    final end = matchBracket(source, m.end - 1);
    if (end > 0) spans.add((start: m.start, end: end));
  }
  final full = <int, String>{};
  final out = <String>[];
  for (var i = 0; i < spans.length; i++) {
    final span = spans[i];
    // Children are the spans that start inside this one.
    final children = [
      for (final other in spans)
        if (other.start > span.start && other.end < span.end) other,
    ];
    String? own;
    for (final m
        in _pathArg.allMatches(source.substring(span.start, span.end))) {
      final at = span.start + m.start;
      if (children.every((c) => at < c.start || at > c.end)) {
        own = m.group(2);
        break;
      }
    }
    if (own == null) continue;
    var parent = '';
    for (var j = i - 1; j >= 0; j--) {
      if (spans[j].start < span.start &&
          spans[j].end > span.end &&
          full.containsKey(j)) {
        parent = full[j]!;
        break;
      }
    }
    full[i] = _join(parent, own);
    out.add(full[i]!);
  }
  return out;
}

/// Literal keys of a `routes: {...}` map and `case '/x':` labels of an
/// `onGenerateRoute` switch.
({List<String> map, List<String> generated}) findNamedRoutes(String source) {
  final map = <String>[];
  for (final m in RegExp(r'\broutes:\s*(?:<[^>]*>\s*)?\{').allMatches(source)) {
    final end = matchBracket(source, m.end - 1);
    if (end < 0) continue;
    final body = source.substring(m.end, end);
    for (final k in RegExp(r'''(['"])(/[^'"]*)\1\s*:''').allMatches(body)) {
      map.add(k.group(2)!);
    }
  }
  final generated = <String>[];
  if (source.contains('onGenerateRoute')) {
    for (final k
        in RegExp(r'''\bcase\s+(['"])(/[^'"]*)\1\s*:''').allMatches(source)) {
      generated.add(k.group(2)!);
    }
  }
  return (map: map, generated: generated);
}

const Set<String> _keywords = {
  'const', 'true', 'false', 'null', 'new', 'this', 'super', 'async', 'await',
  'context', 'child', 'key', 'is', 'as', 'in', 'if', 'else', 'for', //
};

/// Lower-case names in [expression] that are used as values: not a named
/// argument label, not a call, not a member access. In a `runApp(...)`
/// argument these are usually variables that exist only inside `main()`.
List<String> findLocalNames(String expression) {
  final cleaned = expression
      .replaceAll(RegExp("'[^']*'"), "''")
      .replaceAll(RegExp('"[^"]*"'), "''");
  final declared = <String>{
    for (final m
        in RegExp(r'\(([^()]*)\)\s*(?:async\s*)?(?:=>|\{)').allMatches(cleaned))
      for (final p in m.group(1)!.split(','))
        if (p.trim().isNotEmpty) p.trim().split(RegExp(r'\s+')).last,
  };
  final out = <String>{};
  for (final m in RegExp(r'(?<![.\w$])([a-z_][A-Za-z0-9_]*)\b(?!\s*[:(.<])')
      .allMatches(cleaned)) {
    final name = m.group(1)!;
    if (!_keywords.contains(name) && !declared.contains(name)) out.add(name);
  }
  return out.toList();
}

/// Import directives of [source], with relative paths rewritten against
/// [fileRelativeToLib] as `package:[packageName]/...` imports.
List<String> rewriteImports(
    String source, String fileRelativeToLib, String packageName) {
  final out = <String>[];
  final dir = fileRelativeToLib.contains('/')
      ? fileRelativeToLib.substring(0, fileRelativeToLib.lastIndexOf('/'))
      : '';
  for (final m
      in RegExp(r"""^\s*import\s+(['"])([^'"]+)\1([^;]*);""", multiLine: true)
          .allMatches(source)) {
    var uri = m.group(2)!;
    if (uri.startsWith('dart:io') || uri.startsWith('dart:ui')) continue;
    if (!uri.contains(':')) {
      final parts = <String>[...dir.split('/').where((p) => p.isNotEmpty)];
      for (final part in uri.split('/')) {
        if (part == '..') {
          if (parts.isNotEmpty) parts.removeLast();
        } else if (part != '.') {
          parts.add(part);
        }
      }
      uri = 'package:$packageName/${parts.join('/')}';
    }
    out.add("import '$uri'${m.group(3)!.trimRight()};");
  }
  return out;
}

/// The expression passed to the first `runApp(` in [source], or empty.
String findRunApp(String source) {
  final m = RegExp(r'\brunApp\s*\(').firstMatch(source);
  if (m == null) return '';
  final end = matchBracket(source, m.end - 1);
  if (end < 0) return '';
  var expr = source.substring(m.end, end).trim();
  if (expr.endsWith(',')) expr = expr.substring(0, expr.length - 1).trim();
  return expr;
}

/// Scans the app at [root]. With [entry] (a path such as
/// `lib/main_dev.dart`) the `runApp` widget is taken from that file only;
/// routes are still collected from all of `lib/`.
Discovery discover(String root, {String entry = ''}) {
  final d = Discovery();
  final pubspec = File('$root/pubspec.yaml');
  if (pubspec.existsSync()) {
    d.packageName = readPackageName(pubspec.readAsStringSync());
  }
  final lib = Directory('$root/lib');
  if (!lib.existsSync()) {
    d.notes.add('no lib/ directory here');
    return d;
  }
  final files = lib
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) =>
          f.path.endsWith('.dart') &&
          !f.path.endsWith('.g.dart') &&
          !f.path.endsWith('.freezed.dart'))
      .toList()
    ..sort((a, b) {
      // lib/main.dart first, then shorter paths.
      final am = a.path.endsWith('lib/main.dart') ? 0 : 1;
      final bm = b.path.endsWith('lib/main.dart') ? 0 : 1;
      return am != bm ? am - bm : a.path.compareTo(b.path);
    });
  final routes = <String>{};
  for (final file in files) {
    final String source;
    try {
      source = stripComments(file.readAsStringSync());
    } on FileSystemException {
      continue;
    }
    final rel = file.path.substring(root.length + 1).replaceAll(r'\', '/');
    if (source.contains('package:flutter/material.dart')) {
      d.usesMaterial = true;
    }
    final materialUi =
        RegExp(r'''package:material_ui/[\w/]+\.dart''').firstMatch(source);
    if (materialUi != null) {
      d
        ..usesMaterial = true
        ..materialImport = materialUi.group(0)!;
    }
    if (d.appExpression.isEmpty && (entry.isEmpty || rel == entry)) {
      final expr = findRunApp(source);
      if (expr.isNotEmpty) {
        d
          ..appExpression = expr
          ..appFile = rel
          ..localNames.addAll(findLocalNames(expr))
          ..appImports.addAll(
            rewriteImports(source, rel.replaceFirst('lib/', ''), d.packageName),
          );
        final main =
            RegExp(r'\bmain\s*\([^)]*\)\s*(async\s*)?\{').firstMatch(source);
        if (main != null) {
          final before =
              source.substring(main.end, source.indexOf('runApp', main.end));
          d.mainHasSetup = before.trim().isNotEmpty;
        }
      }
    }
    final go = findGoRoutes(source);
    if (go.isNotEmpty) d.routeSources.add('go_router');
    final named = findNamedRoutes(source);
    if (named.map.isNotEmpty) d.routeSources.add('routes map');
    if (named.generated.isNotEmpty) d.routeSources.add('onGenerateRoute');
    routes
      ..addAll(go)
      ..addAll(named.map)
      ..addAll(named.generated);
  }
  for (final r in routes) {
    if (r.contains(':') || r.contains('*')) {
      d.parameterised.add(r);
    } else {
      d.routes.add(r);
    }
  }
  if (d.appExpression.isNotEmpty && !d.routes.contains('/')) {
    d.routes.insert(0, '/');
  }
  d.routes.sort((a, b) => a == '/'
      ? -1
      : b == '/'
          ? 1
          : a.compareTo(b));
  if (d.localNames.isNotEmpty) {
    d.notes.add(
      'runApp is given values that exist only inside main(): '
      '${d.localNames.join(', ')}. Replace them with fakes in `app:`',
    );
  }
  if (d.appExpression.isEmpty) {
    d.notes.add('no runApp(...) call found under lib/');
  } else if (d.mainHasSetup) {
    d.notes.add(
      'main() does work before runApp (${d.appFile}); a render skips main(), '
      'so put the equivalent fakes in `setUp:` or `wrap:` of the catalog',
    );
  }
  return d;
}

/// A file-safe screen id for a route location.
String screenIdFor(String location) {
  if (location == '/') return 'home';
  final id = location
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return id.isEmpty ? 'screen' : id;
}

/// Source of a starter catalog for [d].
String scaffoldCatalog(Discovery d) {
  final b = StringBuffer()
    ..writeln('// Screen catalog for `dart run screen_catalog`.')
    ..writeln('//')
    ..writeln(
        '// Generated once by `dart run screen_catalog --init`; edit freely.')
    ..writeln(
        '// It is not named *_test.dart, so a plain `flutter test` skips it.');
  final imports = <String>{
    d.usesMaterial || d.appExpression.isEmpty
        ? "import '${d.materialImport}';"
        : "import 'package:flutter/widgets.dart';",
    ...d.appImports,
    if (d.appExpression.isNotEmpty && d.packageName.isNotEmpty)
      "import 'package:${d.packageName}/${d.appFile.replaceFirst('lib/', '')}';",
    "import 'package:screen_catalog/screen_catalog.dart' as sc;",
  }.toList()
    ..sort();
  b
    ..writeln('// ignore_for_file: unused_import')
    ..writeAll(imports, '\n')
    ..writeln()
    ..writeln()
    ..writeln(
        '// The `sc.` prefix keeps these names clear of classes in your app.')
    ..writeln('final catalog = sc.ScreenCatalog(');
  if (d.appExpression.isNotEmpty) {
    b
      ..writeln(
          '  // The widget your main() passes to runApp. A render does not run')
      ..writeln(
          '  // main(), so anything it sets up (plugins, storage, service')
      ..writeln('  // locators) needs a fake in `setUp:` or `wrap:` below.')
      ..writeln('  app: () => ${d.appExpression},');
    if (d.localNames.isNotEmpty) {
      b.writeln(
          '  // TODO: ${d.localNames.join(', ')} only exist(s) inside main(). '
          'Put fakes here.');
    }
  }
  b
    ..writeln('  // Shell for Screen.widget entries.')
    ..writeln(d.usesMaterial || d.appExpression.isEmpty
        ? '  shell: (child) => MaterialApp(debugShowCheckedModeBanner: false, home: child),'
        : '  // shell: (child) => YourApp(home: child),')
    ..writeln('  // Dependency overrides for every screen, for example:')
    ..writeln(
        '  //   wrap: (child) => ProviderScope(overrides: [...], child: child),')
    ..writeln(
        '  //   wrap: (child) => MultiProvider(providers: [...], child: child),')
    ..writeln(
        '  //   setUp: () async => GetIt.I.registerSingleton<Api>(FakeApi()),')
    ..writeln('  screens: [');
  final used = <String>{};
  for (final route in d.routes) {
    var id = screenIdFor(route);
    var n = 2;
    while (!used.add(id)) {
      id = '${screenIdFor(route)}-${n++}';
    }
    b.writeln("    sc.Screen.route('$id', '$route'),");
  }
  for (final route in d.parameterised) {
    b.writeln(
        "    // Screen.route('${screenIdFor(route)}', '$route'), // fill in the parameters");
  }
  if (d.appExpression.isEmpty) {
    b
      ..writeln(
          '    // No runApp(...) was found. List your screens as widgets:')
      ..writeln(
          "    // sc.Screen.widget('home', (context) => const HomePage()),");
  }
  b
    ..writeln('  ],')
    ..writeln('  // Named data states: empty, long text, error, signed out...')
    ..writeln('  // states: [')
    ..writeln('  //   sc.ScreenState.base,')
    ..writeln(
        "  //   ScreenState('empty', wrap: (child) => /* overrides */ child),")
    ..writeln('  // ],')
    ..writeln(');')
    ..writeln()
    ..writeln('void main() => sc.runScreenCatalog(catalog);');
  return b.toString();
}
