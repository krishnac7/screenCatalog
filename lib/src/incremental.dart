/// Opt-in screen fingerprints and conservative cached-frame validation.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'changed.dart';
import 'config.dart';
import 'shard.dart';

/// Digests rendering inputs and the source import closure. External runtime
/// data and files outside the declared source closure are not tracked.
String screenDigest(
    {required String root,
    required List<String> sources,
    required RunConfig config}) {
  final shaping = config.toJson()
    ..removeWhere((key, value) => const {
          'out',
          'jobs',
          'incremental',
          'cli_start_ms',
          'spawn_ms',
          'git_sha',
          'changed_files',
          'list_only',
        }.contains(key));
  final files = <String>{config.catalogPath, 'pubspec.lock'};
  for (final source in {'lib/main.dart', ...sources}) {
    files.addAll(importClosure(root, source, config.packageName));
  }
  final bytes = BytesBuilder();
  void add(List<int> value) {
    bytes.add(utf8.encode('${value.length}:'));
    bytes.add(value);
  }

  add(utf8.encode(kToolVersion));
  add(utf8.encode(jsonEncode(shaping)));
  for (final path in files.toList()..sort()) {
    add(utf8.encode(path));
    final file = File('$root/$path');
    add(file.existsSync() ? file.readAsBytesSync() : utf8.encode('<missing>'));
  }
  return fnv64(bytes.takeBytes());
}

/// Reads a previous manifest; damaged caches cause a full render.
Map<String, Object?> readPrevious(String path) {
  try {
    return (jsonDecode(File(path).readAsStringSync()) as Map)
        .cast<String, Object?>();
  } on Object {
    return {};
  }
}

/// True only for a successful matching record whose output files still exist.
bool reusableFrame(Map<String, Object?> frame, String digest, String out) {
  if (frame['digest'] != digest ||
      frame['status'] != 'ok' ||
      frame['hash'] is! String) {
    return false;
  }
  final paths = [
    frame['file'],
    if (frame['strip'] != null) frame['strip'],
    for (final step in frame['steps'] as List? ?? [])
      if ((step as Map)['file'] != null) step['file'],
    if (frame['framed'] != null) frame['framed'],
    for (final store in frame['store'] as List? ?? []) (store as Map)['file']
  ];
  return paths.every((path) =>
      path is String &&
      path.isNotEmpty &&
      !path.startsWith('/') &&
      !path.contains('..') &&
      !path.contains(r'\') &&
      File('$out/$path').existsSync());
}
