/// A small PNG writer for opaque 24-bit images, and a pixel comparison.
///
/// Stores reject screenshots that carry an alpha channel, and the engine's
/// own encoder always writes one, so store images are written here.
library;

import 'dart:io';
import 'dart:typed_data';

final Uint32List _crcTable = () {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    table[n] = c;
  }
  return table;
}();

int _crc32(List<int> a, List<int> b) {
  var c = 0xFFFFFFFF;
  for (final byte in a) {
    c = _crcTable[(c ^ byte) & 0xFF] ^ (c >> 8);
  }
  for (final byte in b) {
    c = _crcTable[(c ^ byte) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

void _chunk(BytesBuilder out, String type, List<int> data) {
  final head = ByteData(4)..setUint32(0, data.length);
  final name = type.codeUnits;
  final crc = ByteData(4)..setUint32(0, _crc32(name, data));
  out
    ..add(head.buffer.asUint8List())
    ..add(name)
    ..add(data)
    ..add(crc.buffer.asUint8List());
}

/// Encodes [rgba] (4 bytes per pixel, any alpha ignored) as an RGB PNG with
/// no alpha channel.
Uint8List encodeOpaquePng(Uint8List rgba, int width, int height) {
  if (rgba.length != width * height * 4) {
    throw ArgumentError('rgba has ${rgba.length} bytes, expected '
        '${width * height * 4} for $width x $height');
  }
  final raw = Uint8List((width * 3 + 1) * height);
  var o = 0;
  var i = 0;
  for (var y = 0; y < height; y++) {
    raw[o++] = 0; // filter: none
    for (var x = 0; x < width; x++) {
      raw[o++] = rgba[i];
      raw[o++] = rgba[i + 1];
      raw[o++] = rgba[i + 2];
      i += 4;
    }
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 2) // colour type: truecolour, no alpha
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);
  final out = BytesBuilder()
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  _chunk(out, 'IHDR', header.buffer.asUint8List());
  _chunk(out, 'IDAT', ZLibEncoder(level: 6).convert(raw));
  _chunk(out, 'IEND', const []);
  return out.toBytes();
}

/// Reads width, height and colour type from a PNG header.
({int width, int height, int colorType}) readPngHeader(Uint8List png) {
  if (png.length < 26 || png[1] != 0x50 || png[2] != 0x4E || png[3] != 0x47) {
    throw const FormatException('not a PNG file');
  }
  final data = ByteData.sublistView(png);
  return (
    width: data.getUint32(16),
    height: data.getUint32(20),
    colorType: png[25],
  );
}

/// Tight axis-aligned bounding box around changed pixels.
class DiffBbox {
  /// Creates a bounding box at ([x], [y]) with dimensions [w] x [h].
  const DiffBbox({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  /// Left edge in pixels.
  final int x;

  /// Top edge in pixels.
  final int y;

  /// Width in pixels.
  final int w;

  /// Height in pixels.
  final int h;

  /// JSON object `{x, y, w, h}`.
  Map<String, int> toJson() => {'x': x, 'y': y, 'w': w, 'h': h};
}

/// Result of comparing two pictures.
class PixelDiff {
  /// Creates a result.
  const PixelDiff(
    this.ratio,
    this.changedPixels,
    this.picture, {
    this.bbox,
  });

  /// Share of pixels that differ, 0 to 1. 1 when the sizes differ.
  final double ratio;

  /// Number of differing pixels.
  final int changedPixels;

  /// Tight bounding box of differing pixels, or null when sizes differ or
  /// nothing changed.
  final DiffBbox? bbox;

  /// The new picture faded, with differing pixels in magenta and a crisp
  /// highlight box around [bbox] (RGBA), or null when the sizes differ or
  /// nothing changed.
  final Uint8List? picture;
}

/// Compares two RGBA buffers. A pixel differs when any channel is off by more
/// than [tolerance] (0 to 255).
PixelDiff diffRgba(
  Uint8List before,
  Uint8List after,
  int width,
  int height, {
  int tolerance = 2,
}) {
  final total = width * height;
  if (before.length != after.length || after.length != total * 4) {
    return PixelDiff(1, total, null);
  }
  var changed = 0;
  var minX = width;
  var minY = height;
  var maxX = -1;
  var maxY = -1;
  final out = Uint8List(after.length);
  var i = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final differs = (before[i] - after[i]).abs() > tolerance ||
          (before[i + 1] - after[i + 1]).abs() > tolerance ||
          (before[i + 2] - after[i + 2]).abs() > tolerance;
      if (differs) {
        changed++;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
        out[i] = 0xFF;
        out[i + 1] = 0x00;
        out[i + 2] = 0xC8;
      } else {
        // Fade the unchanged picture towards white so changes stand out.
        out[i] = 255 - ((255 - after[i]) >> 2);
        out[i + 1] = 255 - ((255 - after[i + 1]) >> 2);
        out[i + 2] = 255 - ((255 - after[i + 2]) >> 2);
      }
      out[i + 3] = 0xFF;
      i += 4;
    }
  }
  if (changed == 0) {
    return PixelDiff(0, 0, null);
  }
  final bbox = DiffBbox(
    x: minX,
    y: minY,
    w: maxX - minX + 1,
    h: maxY - minY + 1,
  );
  _drawDiffBox(out, width, height, bbox);
  return PixelDiff(
    total == 0 ? 0 : changed / total,
    changed,
    out,
    bbox: bbox,
  );
}

void _drawDiffBox(Uint8List rgba, int width, int height, DiffBbox bbox) {
  if (width < 1 || height < 1) return;
  const pad = 3;
  final left = (bbox.x - pad).clamp(0, width - 1);
  final top = (bbox.y - pad).clamp(0, height - 1);
  final right = (bbox.x + bbox.w - 1 + pad).clamp(0, width - 1);
  final bottom = (bbox.y + bbox.h - 1 + pad).clamp(0, height - 1);

  void paintPixel(int x, int y) {
    final idx = (y * width + x) * 4;
    // Never overwrite changed magenta pixels (#FF00C8).
    if (rgba[idx] == 0xFF && rgba[idx + 1] == 0x00 && rgba[idx + 2] == 0xC8) {
      return;
    }
    rgba[idx] = 0x00;
    rgba[idx + 1] = 0x66;
    rgba[idx + 2] = 0xFF;
    rgba[idx + 3] = 0xFF;
  }

  for (var x = left; x <= right; x++) {
    paintPixel(x, top);
    if (top + 1 <= bottom) paintPixel(x, top + 1);
    paintPixel(x, bottom);
    if (bottom - 1 >= top) paintPixel(x, bottom - 1);
  }
  for (var y = top; y <= bottom; y++) {
    paintPixel(left, y);
    if (left + 1 <= right) paintPixel(left + 1, y);
    paintPixel(right, y);
    if (right - 1 >= left) paintPixel(right - 1, y);
  }
}

/// Lossless RGBA PNG from an existing read-back, avoiding a second engine
/// conversion. Compression favours throughput without discarding alpha.
Uint8List encodeRgbaPng(Uint8List rgba, int width, int height) {
  if (width < 1 || height < 1 || rgba.length != width * height * 4) {
    throw ArgumentError('invalid RGBA dimensions');
  }
  final stride = width * 4;
  final raw = Uint8List((stride + 1) * height);
  for (var y = 0; y < height; y++) {
    raw.setRange(
        y * (stride + 1) + 1, (y + 1) * (stride + 1), rgba, y * stride);
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, 6);
  final out = BytesBuilder()
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  _chunk(out, 'IHDR', header.buffer.asUint8List());
  _chunk(out, 'IDAT', ZLibEncoder(level: 1).convert(raw));
  _chunk(out, 'IEND', const []);
  return out.toBytes();
}
