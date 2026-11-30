## 0.2.1

- Verified release across macOS and Ubuntu GitHub Actions CI (`flutter analyze`,
  unit/widget tests, E2E suites including the media & custom-font fixtures,
  example render, and `dart pub publish --dry-run`).
- Make E2E fixture tests fall back cleanly to online `flutter pub get` when a
  fresh CI runner does not have fixture dependencies pre-cached.
- Add crisp tight-bounding-box (`diff_bbox`) overlays and metadata to baseline
  pixel diffs, harden null safety, `--changed`, and interactive split-slider
  controls.
- Refresh documentation, showcase previews, and quick-start guides for both
  human developers and AI coding agents.

## 0.2.0

- Add short CLI executable `sc` (same entrypoint as `screen_catalog`); document
  Windows PowerShell `sc` / Service Control collision fallbacks.
- Interactive gallery inspect viewer: keyboard-accessible zoom, baseline/diff/split
  modes, device switch and pair view for multi-`--device` runs, and offline
  baseline copies for `--baseline` runs.
- Export inspect evidence helpers for tests (`inspectRecords`, privacy checks,
  viewport keys, cross-viewport baseline guards).
- Add image fixtures/placeholders, platform-view stand-ins, map markers
  and minimal plugin channels (`CachedNetworkImage` remains unsupported in
  `flutter test` without custom storage setup).
- Add screen sets, request steps, flow strips, overview and bounded full-page captures.
- Add phase timing, experimental sharding (`--jobs`), incremental reuse
  (`--incremental`), and direct RGBA PNG encoding.
- Use structured GitHub Action arguments; validate filenames, numeric input and
  output bounds; guard output ownership, serialize CLI runs, redact define
  metadata, remove transient config, propagate Git/process failures and reject
  baseline overlap.
- Restore media/step provenance through shard merging; correct the 10-inch Play preset.

## 0.1.0

First release.

- `dart run screen_catalog`: renders a catalog of screens inside `flutter test`
  and writes one PNG per screen, state, theme, device, locale and text scale,
  a contact sheet, a static HTML gallery and `manifest.json`.
- First run scaffolds `test/screen_catalog.dart` from the `runApp` widget and
  the routes found in `lib/` (go_router, `MaterialApp(routes:)`,
  `onGenerateRoute`).
- `Screen.route` opens a location through the app's own router;
  `Screen.widget` mounts a widget in a shell; `act` runs before capture.
- States with `setUp`, `wrap`, `afterMount` and `tearDown` for dependency
  overrides with any state-management package.
- Real fonts in the test engine: app fonts, Roboto, the iOS system font on
  macOS, and a colour emoji fallback applied at capture time.
- `--frame` and `--status-bar`: device bezel and status bar drawn by the tool.
- `--store ios,play`: store-size images, optional captions, per-locale folders
  in the layout fastlane `deliver` and `supply` read, 24-bit PNG without alpha.
- `--baseline`, `--update-baseline`, `--fail-on-diff`, `--threshold`:
  comparison with earlier frames and difference pictures.
- `--changed [--base REF]`: only screens whose sources depend on files changed
  in git.
- `--target`, `--dart-define` and `--dart-define-from-file` for apps with
  several entry points and environments.
- `--json` and documented exit codes for scripts and coding agents. Zero
  screens is an error (exit 3).
- Tested on Flutter 3.27.4, 3.41.4 and 3.50.1; see the README for hosts and
  results.
