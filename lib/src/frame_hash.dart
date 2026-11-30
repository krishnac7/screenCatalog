/// Stable pixel digests, independent of the Dart process hash seed.
library;

/// FNV-1a 64 rendered as sixteen hexadecimal digits.
String frameHash(List<int> bytes) {
  var hash = 0xcbf29ce484222325;
  for (final byte in bytes) {
    hash = (hash ^ byte) * 0x100000001b3;
  }
  // Dart VM integers wrap at 64 bits. Split to avoid signed formatting.
  return '${((hash >>> 32) & 0xffffffff).toRadixString(16).padLeft(8, '0')}'
      '${(hash & 0xffffffff).toRadixString(16).padLeft(8, '0')}';
}
