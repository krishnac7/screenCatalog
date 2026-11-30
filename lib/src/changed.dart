/// Which files a screen depends on, from import statements. Pure Dart.
library;

import 'dart:io';

final RegExp _directive = RegExp(
  r'''^\s*(?:import|export|part)\s+([^;]+);''',
  multiLine: true,
);

String _normalise(String path) {
  final out = <String>[];
  for (final part in path.replaceAll(r'\', '/').split('/')) {
    if (part == '.' || part.isEmpty) continue;
    if (part == '..' && out.isNotEmpty) {
      out.removeLast();
    } else {
      out.add(part);
    }
  }
  return out.join('/');
}

/// Files under [root] that [entry] (a path relative to [root]) reaches through
/// `import`, `export` and `part`, itself included. Imports of other packages
/// are ignored; `package:<packageName>/x` resolves to `lib/x`.
Set<String> importClosure(String root, String entry, String packageName) {
  final seen = <String>{};
  final queue = <String>[_normalise(entry)];
  while (queue.isNotEmpty) {
    final path = queue.removeLast();
    if (!seen.add(path)) continue;
    final file = File('$root/$path');
    if (!file.existsSync()) continue;
    final dir =
        path.contains('/') ? path.substring(0, path.lastIndexOf('/')) : '';
    for (final m in _directive.allMatches(file.readAsStringSync())) {
      for (final quoted
          in RegExp(r'''['"]([^'"]+)['"]''').allMatches(m.group(1)!)) {
        final uri = quoted.group(1)!;
        if (uri.startsWith('dart:')) continue;
        if (uri.startsWith('package:')) {
          final prefix = 'package:$packageName/';
          if (packageName.isNotEmpty && uri.startsWith(prefix)) {
            queue.add(_normalise('lib/${uri.substring(prefix.length)}'));
          }
          continue;
        }
        queue.add(_normalise(dir.isEmpty ? uri : '$dir/$uri'));
      }
    }
  }
  return seen;
}

/// Whether a change to any of [changed] can alter every screen: the pubspec,
/// assets, fonts, generated localisations or the catalog file itself.
bool changeTouchesEverything(List<String> changed, String catalogPath) {
  for (final raw in changed) {
    final path = _normalise(raw);
    if (path == 'lib/main.dart' ||
        path == 'pubspec.yaml' ||
        path == 'pubspec.lock' ||
        path == _normalise(catalogPath) ||
        path.startsWith('assets/') ||
        path.startsWith('fonts/') ||
        path.endsWith('.arb') ||
        path == 'l10n.yaml') {
      return true;
    }
  }
  return false;
}

/// Whether a screen built from [sources] is affected by [changed].
bool screenIsAffected({
  required String root,
  required List<String> sources,
  required List<String> changed,
  required String packageName,
}) {
  final entries = sources.isEmpty ? const ['lib/main.dart'] : sources;
  final wanted = changed.map(_normalise).toSet();
  for (final entry in entries) {
    final closure = importClosure(root, entry, packageName);
    if (closure.any(wanted.contains)) return true;
  }
  return false;
}
