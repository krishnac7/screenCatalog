/// Deterministic frame partitioning, shared by the CLI and runner.
library;

import 'dart:math' as math;

/// Frames at indices congruent to [shard] modulo [jobs], in plan order.
List<T> planShard<T>(List<T> frames, int shard, int jobs) {
  if (jobs < 1 || shard < 0 || shard >= jobs) {
    throw ArgumentError('invalid shard $shard of $jobs');
  }
  return [for (var i = shard; i < frames.length; i += jobs) frames[i]];
}

/// Resolves explicit concurrency or the bounded automatic heuristic.
int resolveJobs(String value, {required int frames, required int cores}) {
  if (value == 'auto') {
    return math.max(1, math.min(16, math.min(cores ~/ 2, (frames + 23) ~/ 24)));
  }
  final jobs = int.tryParse(value);
  if (jobs == null || jobs < 1 || jobs > 16) {
    throw const FormatException(
        '--jobs must be a integer from 1 to 16 or auto');
  }
  return jobs;
}

/// Stable FNV-1a 64 digest, including unsigned hexadecimal representation.
String fnv64(Iterable<int> bytes) {
  var hash = 0xcbf29ce484222325;
  for (final byte in bytes) {
    hash = (hash ^ byte) * 0x100000001b3;
  }
  return (hash >>> 32).toRadixString(16).padLeft(8, '0') +
      (hash & 0xffffffff).toRadixString(16).padLeft(8, '0');
}
