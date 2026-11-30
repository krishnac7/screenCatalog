/// Deterministic generated pictures. No engine or network is needed.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import '../png.dart';

/// FNV-1a seed for generated artwork.
int mediaSeed(String value) {
  var hash = 0x811c9dc5;
  for (final byte in value.codeUnits) {
    hash = ((hash ^ byte) * 0x01000193) & 0xffffffff;
  }
  return hash;
}

(int, int) _size(Uri url) {
  int? w = int.tryParse(
      url.queryParameters['w'] ?? url.queryParameters['width'] ?? '');
  int? h = int.tryParse(
      url.queryParameters['h'] ?? url.queryParameters['height'] ?? '');
  if (w == null && h == null) {
    final token = RegExp(r'(\d{2,4})x(\d{2,4})').firstMatch(url.toString());
    final tail = RegExp(r'/(\d+)(?:/(\d+))?/?$').firstMatch(url.path);
    if (token != null) {
      w = int.parse(token[1]!);
      h = int.parse(token[2]!);
    } else if (tail != null) {
      w = int.parse(tail[1]!);
      h = int.parse(tail[2] ?? tail[1]!);
    }
  }
  return ((w ?? h ?? 512).clamp(16, 1024), (h ?? w ?? 512).clamp(16, 1024));
}

/// Whether a URL suggests a person's avatar.
bool avatarUrl(Uri url) =>
    RegExp('avatar|gravatar|profile|user|photoURL|googleusercontent',
            caseSensitive: false)
        .hasMatch('${url.host}${url.path}');

List<int> _color(int seed) =>
    List.generate(3, (i) => 155 + ((seed >> (i * 8)) & 63));

/// Generates a sized gradient or an avatar silhouette.
Uint8List placeholderPng(Uri url) {
  final (w, h) = _size(url);
  final seed = mediaSeed(url.toString());
  final a = _color(seed), b = _color(mediaSeed('$seed/other'));
  final avatar = avatarUrl(url);
  final rgba = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final t = (x / w + y / h) / 2;
      final head = math.pow((x - w * .5) / (w * .17), 2) +
              math.pow((y - h * .36) / (h * .17), 2) <
          1;
      final shoulders = math.pow((x - w * .5) / (w * .34), 2) +
              math.pow((y - h * .87) / (h * .34), 2) <
          1;
      final i = (y * w + x) * 4;
      for (var c = 0; c < 3; c++) {
        rgba[i + c] = avatar
            ? (head || shoulders ? a[c] - 55 : a[c])
            : (a[c] * (1 - t) + b[c] * t).round();
      }
      rgba[i + 3] = 255;
    }
  }
  return encodeOpaquePng(rgba, w, h);
}

/// Generates a deterministic map tile, without implying real geography.
Uint8List placeholderTile(int z, int x, int y, {int size = 256}) {
  final seed = mediaSeed('$z/$x/$y');
  final rgba = Uint8List(size * size * 4);
  for (var row = 0; row < size; row++) {
    for (var col = 0; col < size; col++) {
      var color = 0xE8EAE3;
      if (row % 64 == 0 || col % 64 == 0) color = 0xDADCD3;
      if ((col - size * .7).abs() < size * .17 &&
          (row - size * .3).abs() < size * .2) {
        color = 0xB5D0E8;
      }
      if ((row - col * .4 - (seed % 70)).abs() < 3 ||
          (col - row * .3 - size * .2).abs() < 3) {
        color = 0xffffff;
      }
      final i = (row * size + col) * 4;
      rgba[i] = color >> 16;
      rgba[i + 1] = (color >> 8) & 255;
      rgba[i + 2] = color & 255;
      rgba[i + 3] = 255;
    }
  }
  return encodeOpaquePng(rgba, size, size);
}

/// Generates a simple SVG rectangle with URL-derived size and colour.
String placeholderSvg(Uri url) {
  final (w, h) = _size(url);
  final color = _color(mediaSeed(url.toString()))
      .map((v) => v.toRadixString(16).padLeft(2, '0'))
      .join();
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $w $h"><rect width="$w" height="$h" fill="#$color"/></svg>';
}
