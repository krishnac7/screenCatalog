import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/cli.dart';
import 'package:screen_catalog/src/discovery.dart';

void main() {
  test('go_router routes are joined to their parents', () {
    const source = '''
final router = GoRouter(routes: [
  GoRoute(path: '/', builder: (c, s) => const Home(), routes: [
    GoRoute(path: 'settings', builder: (c, s) => const Settings()),
    GoRoute(name: 'item', path: 'items/:id', builder: (c, s) => Item(s.pathParameters['id']!)),
  ]),
  ShellRoute(builder: shell, routes: [
    GoRoute(path: '/inbox', builder: (c, s) => const Inbox(), routes: [
      GoRoute(path: 'archive', builder: (c, s) => const Archive()),
    ]),
  ]),
]);
''';
    expect(findGoRoutes(source),
        ['/', '/settings', '/items/:id', '/inbox', '/inbox/archive']);
  });

  test('named routes come from the routes map and onGenerateRoute', () {
    const source = '''
MaterialApp(
  routes: <String, WidgetBuilder>{'/': (c) => A(), '/about': (c) => B(), Other.name: (c) => C()},
  onGenerateRoute: (settings) {
    switch (settings.name) {
      case '/detail': return route();
    }
  },
);
''';
    final found = findNamedRoutes(source);
    expect(found.map, ['/', '/about']);
    expect(found.generated, ['/detail']);
  });

  test('runApp expression is read with nested brackets', () {
    expect(
        findRunApp('void main() { runApp(const MyApp()); }'), 'const MyApp()');
    expect(
      findRunApp(
          'void main() => runApp(ProviderScope(child: MyApp(title: "a)b"),),);'),
      'ProviderScope(child: MyApp(title: "a)b"),)',
    );
    expect(findRunApp('void main() {}'), '');
  });

  test('values that only exist in main() are named', () {
    expect(findLocalNames('const MyApp()'), isEmpty);
    expect(findLocalNames('ProviderScope(child: MyApp(title: "x"))'), isEmpty);
    expect(findLocalNames('App(repo: () => Repo(api: todosApi), prefs: prefs)'),
        ['todosApi', 'prefs']);
    expect(findLocalNames('App(build: (context) => Text(Theme.of(context).x))'),
        isEmpty);
  });

  test('comments are not discovered', () {
    const source = '''
// GoRoute(path: '/old')
/* GoRoute(path: '/older') */
GoRoute(path: '/new', builder: b)
final url = 'https://example.com/a'; // not a comment start inside a string
''';
    expect(findGoRoutes(stripComments(source)), ['/new']);
    expect(stripComments(source), contains('https://example.com/a'));
  });

  test('imports are rewritten as package imports', () {
    const source =
        "import 'src/app.dart';\nimport '../x.dart' show X;\nimport 'dart:io';\nimport 'package:a/a.dart';\n";
    expect(rewriteImports(source, 'boot/main.dart', 'demo'), [
      "import 'package:demo/boot/src/app.dart';",
      "import 'package:demo/x.dart' show X;",
      "import 'package:a/a.dart';",
    ]);
  });

  test('screen ids are file safe', () {
    expect(screenIdFor('/'), 'home');
    expect(screenIdFor('/books/new'), 'books-new');
    expect(screenIdFor('/Über_uns/'), 'ber-uns');
  });

  group('on disk', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('sc_discovery'));
    tearDown(() => dir.deleteSync(recursive: true));

    void write(String path, String text) {
      File('${dir.path}/$path')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(text);
    }

    test('an app with a routes map scaffolds a catalog that names each route',
        () {
      write('pubspec.yaml', 'name: demo_app\n');
      write('lib/main.dart', '''
import 'package:flutter/material.dart';
import 'pages.dart';
void main() => runApp(const DemoApp());
class DemoApp extends StatelessWidget {
  const DemoApp({super.key});
  Widget build(BuildContext context) => MaterialApp(routes: {'/': (c) => Home(), '/about': (c) => About()});
}
''');
      final d = discover(dir.path);
      expect(d.packageName, 'demo_app');
      expect(d.appExpression, 'const DemoApp()');
      expect(d.routes, ['/', '/about']);
      expect(d.mainHasSetup, isFalse);
      final source = scaffoldCatalog(d);
      expect(source, contains("import 'package:demo_app/main.dart';"));
      expect(source, contains("import 'package:demo_app/pages.dart';"));
      expect(source, contains('app: () => const DemoApp(),'));
      expect(source, contains("sc.Screen.route('home', '/'),"));
      expect(source, contains("sc.Screen.route('about', '/about'),"));
      expect(source, contains('void main() => sc.runScreenCatalog(catalog);'));
    });

    test('--target picks the entry file among several mains', () async {
      write('pubspec.yaml', 'name: demo_app\n');
      write('lib/main.dart', 'void main() => runApp(const ProdApp());\n');
      write('lib/main_dev.dart', 'void main() => runApp(const DevApp());\n');
      expect(discover(dir.path).appExpression, 'const ProdApp()');
      final dev = discover(dir.path, entry: 'lib/main_dev.dart');
      expect(dev.appExpression, 'const DevApp()');
      expect(dev.appFile, 'lib/main_dev.dart');
      expect(scaffoldCatalog(dev),
          contains("import 'package:demo_app/main_dev.dart';"));
      final err = StringBuffer();
      final code = await runCli(
        ['--target', 'lib/nope.dart'],
        root: dir.path,
        out: StringBuffer(),
        err: err,
      );
      expect(code, ExitCodes.usage);
      expect('$err', contains('--target lib/nope.dart does not exist'));
    });

    test('an app on package:material_ui gets that import in its catalog', () {
      write('pubspec.yaml', 'name: demo_app\n');
      write('lib/main.dart', '''
import 'package:material_ui/material_ui.dart';
void main() => runApp(const DemoApp());
''');
      final source = scaffoldCatalog(discover(dir.path));
      expect(
          source, contains("import 'package:material_ui/material_ui.dart';"));
      expect(source, isNot(contains('package:flutter/material.dart')));
      expect(source, contains('MaterialApp('));
    });

    test('setup before runApp is pointed out', () {
      write('pubspec.yaml', 'name: demo_app\n');
      write('lib/main.dart', '''
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await Prefs.load();
  runApp(DemoApp(prefs: prefs));
}
''');
      final d = discover(dir.path);
      expect(d.mainHasSetup, isTrue);
      expect(d.localNames, ['prefs']);
      expect(d.notes.join('\n'), contains('only inside main(): prefs'));
    });

    test('zero screens discovered is an error, not an empty success', () async {
      write('pubspec.yaml', 'name: demo_app\n');
      write('lib/util.dart', 'int add(int a, int b) => a + b;\n');
      final err = StringBuffer();
      final out = StringBuffer();
      final code = await runCli([], root: dir.path, out: out, err: err);
      expect(code, ExitCodes.noScreens);
      expect('$err', contains('no screens discovered'));
      expect(File('${dir.path}/test/screen_catalog.dart').existsSync(), isTrue);
    });

    test('a directory without a pubspec is a usage error', () async {
      final err = StringBuffer();
      expect(await runCli([], root: dir.path, err: err), ExitCodes.usage);
    });
  });
}
