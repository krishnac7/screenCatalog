/// Conservative filesystem boundaries for generated catalog artifacts.
library;

import 'dart:io';

/// Resolves a path using the current host's filesystem semantics.
String absolutePath(String root, String path) =>
    Directory.fromUri(Directory(root)
            .absolute
            .uri
            .resolveUri(Uri.directory(path, windows: Platform.isWindows)))
        .absolute
        .path;

/// Rejects links under the output tree before any artifact is read or written.
void checkOutputLinks(String path) {
  final root = Directory(path).absolute;
  if (FileSystemEntity.typeSync(root.path, followLinks: false) ==
      FileSystemEntityType.link) {
    throw FileSystemException('output directory is a symbolic link', root.path);
  }
  if (root.existsSync()) {
    for (final item in root.listSync(recursive: true, followLinks: false)) {
      if (item is Link) {
        throw FileSystemException('output contains a symbolic link', item.path);
      }
    }
  }
}

/// Claims an empty directory, or checks an earlier catalog-owned directory.
/// Existing unowned directories are never adopted or recursively deleted.
void prepareOutput(String path) {
  checkOutputLinks(path);
  final dir = Directory(path)..createSync(recursive: true);
  final marker = File('${dir.path}/.screen_catalog-owned');
  if (!marker.existsSync()) {
    if (dir.listSync().isNotEmpty) {
      throw FileSystemException(
          'output is not an empty or catalog-owned directory; choose a new --out',
          path);
    }
    marker.writeAsStringSync('screen_catalog output v1\n');
  } else if (marker.readAsStringSync() != 'screen_catalog output v1\n') {
    throw FileSystemException('invalid output ownership marker', path);
  }
}

/// True when two resolved directory trees overlap.
bool pathsOverlap(String a, String b) {
  String normalized(String p) {
    var directory = Directory(p).absolute;
    final suffix = <String>[];
    while (!directory.existsSync() && directory.parent.path != directory.path) {
      suffix.insert(
          0, directory.uri.pathSegments.where((s) => s.isNotEmpty).last);
      directory = directory.parent;
    }
    var result = directory.resolveSymbolicLinksSync();
    if (suffix.isNotEmpty) {
      result =
          '$result${Platform.pathSeparator}${suffix.join(Platform.pathSeparator)}';
    }
    if (Platform.isWindows) result = result.toLowerCase();
    return result.endsWith(Platform.pathSeparator)
        ? result
        : '$result${Platform.pathSeparator}';
  }

  final x = normalized(a), y = normalized(b);
  return x.startsWith(y) || y.startsWith(x);
}
