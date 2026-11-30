/// HTTP image resolution for a deterministic catalog run.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../render.dart';
import 'media.dart';
import 'placeholder.dart';

/// Supplies fixtures, cached downloads and generated pictures.
class CatalogHttpOverrides extends HttpOverrides {
  /// Uses this run's media settings and event sink.
  CatalogHttpOverrides(this.session);

  /// The owning render run.
  final RenderSession session;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _Client(this, context);

  Future<HttpClientResponse> _resolve(
      String method, Uri url, SecurityContext? context) async {
    _Response answer(List<int> bytes, String type, String how,
        {int status = 200}) {
      session.mediaEvents.add(MediaEvent('$url', 'image', how));
      return _Response(method == 'HEAD' ? const [] : bytes, type, status,
          length: bytes.length);
    }

    if (method != 'GET' && method != 'HEAD') {
      return answer([], '', 'refused', status: 400);
    }
    for (final fixture in session.catalog.media.images) {
      if (!mediaMatches(fixture.pattern, '$url')) continue;
      final file = File(fixture.file);
      if (!file.existsSync()) {
        final error =
            'image fixture ${fixture.pattern}: missing ${fixture.file}';
        session.mediaErrors.add(error);
        return answer([], '', 'refused', status: 400);
      }
      return answer(
          file.readAsBytesSync(), _contentType(fixture.file), 'fixture');
    }
    final path = url.path.toLowerCase();
    final ext = path.split('/').last.split('.');
    final suffix = ext.length > 1 ? ext.last : '';
    final excluded = url.host.toLowerCase().startsWith('api.') ||
        path.contains('/api/') ||
        const [
          'json',
          'txt',
          'html',
          'htm',
          'xml',
          'js',
          'css',
          'csv',
          'pdf',
          'ttf',
          'otf',
          'woff',
          'woff2',
          'mp4',
          'mov',
          'm3u8',
          'mp3',
          'wav',
          'zip',
          'pbf',
          'mvt'
        ].contains(suffix);
    if (excluded) return answer([], '', 'refused', status: 400);
    final ci = session.environment['CI'] ?? '';
    final onCI = ci.isNotEmpty && ci != 'false' && ci != '0';
    if (session.config.images == 'fetch') {
      if (onCI) {
        session.mediaWarnings.add('--images fetch is ignored on CI');
      } else {
        try {
          final key = _hash64('$url');
          final base = '${session.config.imageCache}/$key';
          final data = File('$base.bin'), metadata = File('$base.json');
          if (data.existsSync() && metadata.existsSync()) {
            final json = jsonDecode(metadata.readAsStringSync()) as Map;
            if (json['url'] == '$url') {
              return answer(data.readAsBytesSync(),
                  json['content_type'] as String, 'cache');
            }
          }
          final fetched = Zone.root.run(() async {
            final client = super.createHttpClient(context);
            client.connectionTimeout = const Duration(seconds: 8);
            try {
              final request = await client.getUrl(url);
              final response =
                  await request.close().timeout(const Duration(seconds: 8));
              if (response.statusCode != 200) {
                throw HttpException('HTTP ${response.statusCode}', uri: url);
              }
              final bytes = await response.fold<List<int>>([],
                  (a, b) => a..addAll(b)).timeout(const Duration(seconds: 8));
              final type = response.headers.contentType?.mimeType ??
                  _contentType(url.path);
              data.parent.createSync(recursive: true);
              data.writeAsBytesSync(bytes);
              metadata.writeAsStringSync(jsonEncode({
                'url': '$url',
                'content_type': type,
                'fetched_at': DateTime.now().toUtc().toIso8601String()
              }));
              return (bytes, type);
            } finally {
              client.close(force: true);
            }
          });
          session.pendingMedia.add(Zone.root.run(() => fetched
              .then<void>((v) {}, onError: (Object e, StackTrace s) {})));
          final (bytes, type) = await fetched;
          return answer(bytes, type, 'fetched');
        } on Object catch (e) {
          session.frameMediaWarnings.add('image fetch failed: $url: $e');
        }
      }
    }
    if (!excluded && session.catalog.media.placeholders) {
      final tile =
          RegExp(r'/(\d+)/(\d+)/(\d+)(?:@2x)?(?:\.(?:png|jpg|jpeg|webp))?$')
              .firstMatch(path);
      if (tile != null && int.parse(tile[1]!) <= 22) {
        return answer(
            placeholderTile(
                int.parse(tile[1]!), int.parse(tile[2]!), int.parse(tile[3]!)),
            'image/png',
            'placeholder-tile');
      }
      if (suffix == 'svg') {
        return answer(
            utf8.encode(placeholderSvg(url)), 'image/svg+xml', 'placeholder');
      }
      if (suffix.isEmpty ||
          const ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'avif', 'heic']
              .contains(suffix)) {
        return answer(placeholderPng(url), 'image/png',
            avatarUrl(url) ? 'placeholder-avatar' : 'placeholder');
      }
    }
    return answer([], '', 'refused', status: 400);
  }
}

String _contentType(String path) {
  final ext = path.split('.').last.toLowerCase();
  return {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'svg': 'image/svg+xml',
        'gif': 'image/gif',
        'webp': 'image/webp',
        'bmp': 'image/bmp',
        'avif': 'image/avif',
        'heic': 'image/heic'
      }[ext] ??
      'image/png';
}

String _hash64(String value) {
  var h = BigInt.parse('cbf29ce484222325', radix: 16);
  final prime = BigInt.parse('100000001b3', radix: 16),
      mask = (BigInt.one << 64) - BigInt.one;
  for (final b in utf8.encode(value)) {
    h = ((h ^ BigInt.from(b)) * prime) & mask;
  }
  return h.toRadixString(16).padLeft(16, '0');
}

class _Client implements HttpClient {
  _Client(this.resolver, this.context);
  final CatalogHttpOverrides resolver;
  final SecurityContext? context;
  @override
  bool autoUncompress = false;
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _Request(() => resolver._resolve(method.toUpperCase(), url, context));
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);
  @override
  Future<HttpClientRequest> open(
          String method, String host, int port, String path) =>
      openUrl(method, Uri.parse('http://$host:$port$path'));
  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      open('GET', host, port, path);
  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request implements HttpClientRequest {
  _Request(this.resolve);
  final Future<HttpClientResponse> Function() resolve;
  @override
  final HttpHeaders headers = _Headers('');
  @override
  Encoding encoding = utf8;
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  int contentLength = -1;
  @override
  bool persistentConnection = true;
  @override
  void add(List<int> data) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await stream.drain<void>();
  }

  @override
  void write(Object? object) {}
  @override
  Future<HttpClientResponse> close() => resolve();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.bytes, String type, this.statusCode, {required int length})
      : headers = _Headers(type),
        contentLength = length;
  final List<int> bytes;
  @override
  final int statusCode;
  @override
  String get reasonPhrase => statusCode == 200 ? 'OK' : 'Bad Request';
  @override
  final int contentLength;
  @override
  final HttpHeaders headers;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  bool get isRedirect => false;
  @override
  List<RedirectInfo> get redirects => const [];
  @override
  bool get persistentConnection => false;
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(bytes).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Headers implements HttpHeaders {
  _Headers(String type) {
    if (type.isNotEmpty) set('content-type', type);
  }
  final Map<String, List<String>> values = {};
  @override
  List<String>? operator [](String name) => values[name.toLowerCase()];
  @override
  String? value(String name) => this[name]?.join(', ');
  @override
  ContentType? get contentType => value('content-type') == null
      ? null
      : ContentType.parse(value('content-type')!);
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    values[name.toLowerCase()] = ['$value'];
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    (values[name.toLowerCase()] ??= []).add('$value');
  }

  @override
  void forEach(void Function(String, List<String>) action) =>
      values.forEach(action);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
