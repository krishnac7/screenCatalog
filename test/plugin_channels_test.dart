import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/media/plugin_channels.dart';

void main() {
  test('path provider uses isolated run directories and correct envelopes',
      () async {
    final channels = PluginChannels();
    final second = PluginChannels();
    addTearDown(channels.dispose);
    addTearDown(second.dispose);
    const codec = StandardMethodCodec();
    Future<Object?> path(String method) async =>
        codec.decodeEnvelope((await channels.handle(
            'plugins.flutter.io/path_provider',
            codec.encodeMethodCall(MethodCall(method))))!);
    final dir = await path('getTemporaryDirectory') as String;
    expect(Directory(dir).existsSync(), isTrue);
    expect(await path('getApplicationSupportDirectory'), dir);
    expect(await path('getExternalStorageDirectories'), [dir]);
    final other = codec.decodeEnvelope((await second.handle(
        'plugins.flutter.io/path_provider',
        codec.encodeMethodCall(const MethodCall('getTemporaryDirectory'))))!);
    expect(other, isNot(dir));
    final pigeon = await channels.handle(
        'dev.flutter.pigeon.path_provider_foundation.PathProviderApi.getDirectoryPath',
        null);
    expect(const StandardMessageCodec().decodeMessage(pigeon), [dir]);
    final list = await channels.handle(
        'dev.flutter.pigeon.path_provider_android.PathProviderApi.getExternalStoragePaths',
        null);
    expect(const StandardMessageCodec().decodeMessage(list), [
      [dir]
    ]);
    channels.dispose();
    expect(Directory(dir).existsSync(), isFalse);
  });
  test('sqflite answers the cache protocol without claiming stored query rows',
      () async {
    final channels = PluginChannels();
    addTearDown(channels.dispose);
    const codec = StandardMethodCodec();
    Future<Object?> call(String method) async =>
        codec.decodeEnvelope((await channels.handle('com.tekartik.sqflite',
            codec.encodeMethodCall(MethodCall(method))))!);
    expect(await call('openDatabase'), {'id': 1});
    expect(await call('openDatabase'), {'id': 2});
    expect(await call('insert'), 1);
    expect(await call('insert'), 2);
    expect(await call('query'), isEmpty);
    expect(await call('update'), 0);
    expect(await call('delete'), 0);
    expect(await call('batch'), isEmpty);
    for (final method in ['execute', 'closeDatabase', 'options', 'debugMode']) {
      expect(await call(method), isNull);
    }
    expect(Directory(await call('getDatabasesPath') as String).existsSync(),
        isTrue);
    expect(channels.supports('unrelated/plugin'), isFalse);
  });
}
