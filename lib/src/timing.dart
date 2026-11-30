/// Phase measurements shared by the CLI and test runner.
library;

import 'config.dart';

/// Builds millisecond timings from real wall-clock process boundaries.
/// Direct test invocation has no CLI boundaries and uses [fallbackWallMs].
Map<String, Object?> buildTiming(
  RunConfig config, {
  int? firstFrameMs,
  required Iterable<int> frameMs,
  required int sheetMs,
  required int nowMs,
  int fallbackWallMs = 0,
}) =>
    {
      'tool_ms': config.spawnMs == null || config.cliStartMs == null
          ? 0
          : config.spawnMs! - config.cliStartMs!,
      'boot_ms': config.spawnMs == null || firstFrameMs == null
          ? 0
          : firstFrameMs - config.spawnMs!,
      'frames_ms': frameMs.fold<int>(0, (sum, ms) => sum + ms),
      'sheet_ms': sheetMs,
      'wall_ms': config.cliStartMs == null
          ? fallbackWallMs
          : nowMs - config.cliStartMs!,
    };
