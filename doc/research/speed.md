# Speed measurements

Measured on an Apple M1 MacBook Air (macOS 27.2.1, Flutter 3.41.4) using
`example/`. Background system activity was present during the runs, so these
are observed timings rather than isolated hardware microbenchmarks.
The Flutter tester process used the SDK's darwin-x64 engine.

## P0: phase split

Three sequential runs per workload, after the package suites warmed caches:

- A: `dart run screen_catalog --json`
- B: `dart run screen_catalog --state all --device phone,tablet,android --json`

All times below are milliseconds. Tool starts at CLI entry (excluding the
parent `dart run` launcher), boot ends at the first frame callback, frames
sums the renderer's stopwatch durations, and sheet covers contact-sheet
assembly. Wall ends after test-process completion and log parsing, before
gallery/baseline writing. External wall, measured with Python's
`time.monotonic()`, includes the whole command. Phase sums need not equal wall:
test scheduling, manifest writes and process shutdown are also work.

| Workload | Run | Frames | Tool | Boot | Frames ms | Sheet | Wall | External wall |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| A | 1 | 12 | 740 | 5350 | 11377 | 615 | 18991 | 19645 |
| A | 2 | 12 | 719 | 5560 | 11495 | 648 | 19311 | 19886 |
| A | 3 | 12 | 846 | 5645 | 11817 | 691 | 19877 | 20485 |
| A | median | 12 | 740 | 5560 | 11495 | 648 | 19311 | 19886 |
| B | 1 | 144 | 740 | 5293 | 89024 | 5906 | 103804 | 104400 |
| B | 2 | 144 | 555 | 4140 | 47159 | 6756 | 60345 | 60844 |
| B | 3 | 144 | 610 | 3028 | 43665 | 2292 | 50963 | 51468 |
| B | median | 144 | 610 | 4140 | 47159 | 5906 | 60345 | 60844 |

Rendering dominates both workloads (median frame phase: A 11495 ms; B
47159 ms). Sharding is therefore worth measuring next. Run-to-run variance
was substantial: B wall time ranged from 50963 to 103804 ms. Phase medians
are computed independently. No PNG encoder optimization is justified by
these data because encoding was not measured separately.


## S-P1: parallel shards, before the frame optimization

Measured on a MacBook Air (Apple M1, macOS 27.2.1,
Flutter 3.41.4), in the same isolated checkout as P0. Workload B is 144 frames:
`dart run screen_catalog --state all --device phone,tablet,android --jobs N --json`.
Three runs per job count, interleaved 1, 2, 4 within each round; warm caches.
These runs include stable RGBA hashing and subphase instrumentation. They
precede the RGBA PNG writer and removal of the duplicate hash traversal.

All values are measured milliseconds. Frame sums overlap in parallel runs;
they must not be added to wall time. External wall includes the Dart launcher.

| Jobs | Run | Tool | Boot | Frames sum | Sheet | Wall | External wall |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 320 | 1697 | 31034 | 2107 | 36111 | 36243 |
| 1 | 2 | 333 | 1766 | 30881 | 2485 | 36423 | 36625 |
| 1 | 3 | 354 | 2044 | 37886 | 3354 | 45026 | 45304 |
| 1 | median | 333 | 1766 | 31034 | 2485 | 36423 | 36625 |
| 2 | 1 | 353 | 1939 | 36928 | 2679 | 24194 | 24451 |
| 2 | 2 | 356 | 2089 | 35630 | 2075 | 22904 | 23119 |
| 2 | 3 | 459 | 3203 | 68913 | 5260 | 44877 | 45467 |
| 2 | median | 356 | 2089 | 36928 | 2679 | 24194 | 24451 |
| 4 | 1 | 409 | 3037 | 56548 | 2507 | 20940 | 21188 |
| 4 | 2 | 326 | 2101 | 56217 | 2760 | 20163 | 20303 |
| 4 | 3 | 628 | 4826 | 138487 | 3569 | 46308 | 46916 |
| 4 | median | 409 | 3037 | 56548 | 2760 | 20940 | 21188 |

The median CLI wall fell from 36,423 ms at one job to 24,194 ms at two and
20,940 ms at four. The third round was slower: 45,026 / 44,877 / 46,308 ms.
Thus parallelism helped the median on this host, but did not improve
every run. `--jobs` remains experimental; default is 1. `auto` uses
`max(1, min(cores ~/ 2, ceil(frames / 24)))` and incurs a separate list-only
planning invocation, which is included in tool time. Explicit-job measurements
above do not include that probe.

### Inside a frame

P0 had no subphase profile, so this continuation measured the previously
unresolved split. In B run 1 at one job, PNG encoding took 14,150.531 ms out
of 31,034 ms frame time (45.6%); the two hash traversals took 10,925.082 ms
(35.2%). Settle pumps took 944.301 ms (3.0%), rasterization 681.038 ms and
pixel read-back 655.763 ms. These are sums of Stopwatch measurements, not
simulated pump durations. They justify investigating PNG encoding under the
plan's >10% rule. Pump counts and simulated elapsed time were left unchanged.

The candidate writes lossless RGBA PNGs directly from the existing read-back,
using zlib level 1 and preserving alpha. It also derives the legacy pixelHash
from the stable FNV64 digest, avoiding the second full pixel traversal. This
trades PNG compression density for throughput; it does not discard pixels.
Raw measured pre-optimization records: [before.json](benchmarks/before.json).

### Final candidate: workload B after the frame optimization

Same host and command, again three runs per job count in interleaved rounds.
Every run exited zero, rendered 144 frames, and matched every pre-optimization
RGBA hash. Times are milliseconds; medians are computed independently.

| Jobs | Run | Tool | Boot | Frames sum | Sheet | Wall | External wall |
|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 1 | 367 | 1742 | 11220 | 2077 | 16441 | 16563 |
| 1 | 2 | 520 | 3197 | 14644 | 2221 | 21831 | 22162 |
| 1 | 3 | 417 | 1615 | 10666 | 1739 | 15369 | 15580 |
| 1 | median | 417 | 1742 | 11220 | 2077 | 16441 | 16563 |
| 2 | 1 | 452 | 1909 | 15483 | 2156 | 13129 | 13406 |
| 2 | 2 | 372 | 1975 | 16465 | 1818 | 13316 | 13539 |
| 2 | 3 | 314 | 1651 | 16407 | 1956 | 13201 | 13286 |
| 2 | median | 372 | 1909 | 16407 | 1956 | 13201 | 13406 |
| 4 | 1 | 501 | 3419 | 61208 | 2451 | 23441 | 23800 |
| 4 | 2 | 410 | 1827 | 25076 | 1848 | 11244 | 11433 |
| 4 | 3 | 480 | 2069 | 26530 | 1889 | 12062 | 12312 |
| 4 | median | 480 | 2069 | 26530 | 1889 | 12062 | 12312 |

Serial before/after medians (three B runs each, milliseconds):

| Measurement | Before | After |
|---|---:|---:|
| Frame sum | 31034.000 | 11220.000 |
| PNG encoding | 14284.499 | 1812.790 |
| Hashing | 10925.082 | 3341.700 |
| Settle pumps | 1013.876 | 939.864 |
| Read-back | 655.763 | 793.778 |
| CLI wall | 36423.000 | 16441.000 |

The final median CLI wall is 16,441 ms at one job,
13,201 ms at two, and 12,062 ms at four. The serial
before/after median fell by 54.9%. This is an observed
comparison, not an isolated causal estimate: host load varied, and both PNG
encoding and duplicate hashing changed together. Four jobs still regressed
in one final run (23,441 ms), so the default remains 1 and the flag experimental.

The 144 frame PNGs total 18,145,129 bytes before and 25,124,896 bytes after
(38.5% larger). All nine final runs produced that same byte total. Alpha
preservation is covered by an opaque/transparent/semitransparent decoded-pixel
round-trip test. Raw final measurements: [after.json](benchmarks/after.json).
[Candidate fingerprints](benchmarks/candidate.json) bind the final source
and test files to the 85-test pass. No Flutter 3.27 runtime execution is claimed;
the declared Flutter 3.27 / Dart 3.6 floors and core dependencies are unchanged.

## S-P2: incremental reuse

`--incremental` retains successful frame records when the screen fingerprint
matches and all its output files exist. The fingerprint includes tool and
Flutter versions, rendering configuration, catalog text, pubspec.lock,
CLI definition-file contents, and the import closure of the screen's sources.
Concurrency, output location and run timestamps do not invalidate pixels.
Source-less screens use lib/main.dart. Reuse is per screen: a missing file
invalidates all planned frames of that screen. Baseline comparisons and real
network access bypass reuse. Contact sheets and galleries are rebuilt.

This is opt-in: data read from outside lib/ is not tracked. More precisely,
only declared source closures and the listed configuration files are hashed;
dynamically loaded data/assets are not discovered. Use a fresh non-incremental
run when those inputs change. Errors are never reused.

The example e2e test observed 12 reused frames and zero rendered on a second
run (including changing jobs from 1 to 2). Editing only settings_screen.dart
then rendered its two frames and reused the other ten. Removing one output
also forced its screen to render. These are checked counts, not latency claims.

Reused frame records retain their previous per-frame timings; the current run
excludes them from `timing.frames_ms` and reports them separately in `totals.reused`.

A separate final workload-B `--baseline <saved-before>/frames --fail-on-diff`
run exited 0: 144 planned/rendered, zero errors, zero changed frames, and every
decoded-pixel diff ratio zero. This confirms the new PNGs decode to the original
pixels, in addition to RGBA hash equality. Its baseline-comparison timings are
not included in the performance tables. [Receipt](benchmarks/pixel_check.json).
