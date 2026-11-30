import 'package:flutter_test/flutter_test.dart';
import 'package:screen_catalog/src/shard.dart';
import 'package:screen_catalog/src/cli.dart';

void main() {
  test('FNV64 matches known vectors', () {
    expect(fnv64([]), 'cbf29ce484222325');
    expect(fnv64('hello'.codeUnits), 'a430d84680aabd0b');
  });
  test('planShard is deterministic and covers every frame once', () {
    final frames = List.generate(53, (i) => i);
    final shards = [for (var i = 0; i < 4; i++) planShard(frames, i, 4)];
    expect(shards[0], frames.where((i) => i % 4 == 0));
    expect(shards.expand((s) => s).toList()..sort(), frames);
    expect(planShard(frames, 3, 4), shards[3]);
    expect(planShard([1], 3, 4), isEmpty);
    expect(() => planShard(frames, 0, 0), throwsArgumentError);
  });
  test('auto jobs follows cores and frame count', () {
    expect(resolveJobs('auto', frames: 144, cores: 8), 4);
    expect(resolveJobs('auto', frames: 25, cores: 16), 2);
    expect(resolveJobs('auto', frames: 0, cores: 1), 1);
    expect(resolveJobs('4', frames: 1, cores: 2), 4);
    expect(() => configFrom(parseArgs(['--jobs', '0'])), throwsFormatException);
    expect(configFrom(parseArgs(['--jobs', '2'])).jobs, '2');
  });
}
