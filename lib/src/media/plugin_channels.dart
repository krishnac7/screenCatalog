/// Minimal plugin protocol substitutes for offline media rendering.
library;

import 'dart:io';
import 'package:flutter/services.dart';

/// Per-run directory and database handles; not a persistent SQL database.
class PluginChannels {
  Directory? _directory;
  int _databaseId = 0;
  int _rowId = 0;

  String get _path => (_directory ??=
          Directory.systemTemp.createTempSync('screen_catalog_plugins_'))
      .path;

  /// Whether this object understands [channel].
  bool supports(String channel) =>
      channel == 'plugins.flutter.io/path_provider' ||
      channel == 'com.tekartik.sqflite' ||
      channel.startsWith(
          'dev.flutter.pigeon.path_provider_android.PathProviderApi.') ||
      channel.startsWith(
          'dev.flutter.pigeon.path_provider_foundation.PathProviderApi.');

  /// Answers known protocols without importing or initializing any plugin.
  Future<ByteData?> handle(String channel, ByteData? message) async {
    if (!supports(channel)) return null;
    if (channel.startsWith('dev.flutter.pigeon.path_provider_')) {
      // No request decoding is needed: all directory types share the sandbox.
      // Pigeon may use custom enum tags, but its response is a standard list.
      final method = channel.split('.')[5];
      final Object? reply = method.startsWith('get')
          ? (method.endsWith('Paths') ? <String>[_path] : _path)
          : null;
      return const StandardMessageCodec().encodeMessage(<Object?>[reply]);
    }
    const codec = StandardMethodCodec();
    if (message == null) return codec.encodeSuccessEnvelope(null);
    final call = codec.decodeMethodCall(message);
    Object? reply;
    if (channel == 'plugins.flutter.io/path_provider') {
      if (call.method.startsWith('get') &&
          call.method.endsWith('Directories')) {
        reply = <String>[_path];
      } else if (call.method.startsWith('get') &&
          call.method.endsWith('Directory')) {
        reply = _path;
      }
    } else {
      // sqflite_common constant.dart and database_mixin.dart accept {'id': n}.
      // Queries deliberately return no rows: this is a protocol stand-in only.
      switch (call.method) {
        case 'getDatabasesPath':
          reply = _path;
        case 'openDatabase':
          reply = <String, Object?>{'id': ++_databaseId};
        case 'query':
        case 'queryCursorNext':
        case 'batch':
          reply = <Object?>[];
        case 'insert':
          reply = ++_rowId;
        case 'update':
        case 'delete':
          reply = 0;
        case 'databaseExists':
          reply = false;
        case 'execute':
        case 'closeDatabase':
        case 'deleteDatabase':
        case 'options':
        case 'debugMode':
          break;
      }
    }
    return codec.encodeSuccessEnvelope(reply);
  }

  /// Removes the temporary filesystem after all frames have finished.
  void dispose() {
    final directory = _directory;
    if (directory != null && directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
    _directory = null;
  }
}
