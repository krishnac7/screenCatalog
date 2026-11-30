import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/config.dart';
import 'package:screen_catalog/src/timing.dart';

void main() {
  test('timing preserves the process boundary and sums frame time', () {
    final config = RunConfig.fromJson({
      'cli_start_ms': 1000,
      'spawn_ms': 1200,
    });
    expect(config.toJson()['cli_start_ms'], 1000);
    expect(config.toJson()['spawn_ms'], 1200);
    expect(
        buildTiming(config,
            firstFrameMs: 1700, frameMs: [20, 30], sheetMs: 40, nowMs: 2000),
        {
          'tool_ms': 200,
          'boot_ms': 500,
          'frames_ms': 50,
          'sheet_ms': 40,
          'wall_ms': 1000,
        });
  });
  test('direct test runs have no invented CLI startup time', () {
    expect(
        buildTiming(const RunConfig(),
            frameMs: [], sheetMs: 0, nowMs: 2000, fallbackWallMs: 12),
        {
          'tool_ms': 0,
          'boot_ms': 0,
          'frames_ms': 0,
          'sheet_ms': 0,
          'wall_ms': 12,
        });
  });
}
