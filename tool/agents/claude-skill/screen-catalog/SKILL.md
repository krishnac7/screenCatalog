---
name: screen-catalog
description: Render registered Flutter screens, states, themes, devices, and store screenshots to PNG inside flutter test without a simulator, inspect offline galleries and frame manifests, compare baselines, and report real device evidence limits. Use after changing Flutter UI or inspecting visual changes.
---

# Screen catalog

Renders real app screens inside `flutter test` using the Flutter SDK only at
runtime. No simulator, no device, and no live sign-in required.

## Steps

1. Check the dependency: `grep -n screen_catalog pubspec.yaml`. If it is
   missing, check whether the project uses a reviewed Git/path source or ask
   before adding `screen_catalog` as a `dev_dependency`.
2. Inspect available screens and devices, then render what changed:
   - `dart run screen_catalog --list`
   - `dart run screen_catalog --devices`
   - `dart run screen_catalog --changed --json`
   - For a named screen across all states: `dart run screen_catalog <id> --state all --json`
3. Inspect the generated output:
   - Read `contact_sheet` first for an overview, then open individual
     `frames[].file` PNGs at full size.
   - Match each frame ID to its entry in `manifest.json` and check `errors`,
     `warnings`, and `media` provenance (fixture vs generated stand-in vs
     cached fetch).
   - Compare like-for-like screen, state, theme, and device against baselines
     using `--baseline DIR --fail-on-diff` (preserve failing diffs for review
     before running `--update-baseline`).
4. Act on exit codes and diagnostics:
   - Exit `0`: every planned frame rendered without errors.
   - Exit `1`: at least one frame has `errors` (exception, error widget, route
     redirect mismatch such as `"asked for X, the app is showing Y"`). Fix the
     cause or add the required fixture state (`wrap`, `setUp`, `afterMount`).
   - Exit `2`: invalid CLI flags.
   - Exit `3`: nothing to render (empty catalog, filter matched nothing, or
     starter catalog requires fakes for dependencies constructed in `main()`).
   - Exit `4`: `--fail-on-diff` detected pixel differences vs baseline.
   - Exit `5`: `flutter test` failed to compile or run (check JSON `hint`).
   - `warnings` containing `"overflowed"`: layout overflow at that viewport or
     text scale; fix before reporting clean.
5. When adding a new screen or state to the app, register it in
   `test/screen_catalog.dart` in the same change.

## Useful flags

- `--theme light|dark`
- `--device phone,tablet,android` (`--devices` lists all built-in devices)
- `--locale en-US,de-DE`
- `--text-scale 1,1.3,2`
- `--frame` (generic bezel + status bar) or `--status-bar`
- `--baseline DIR --fail-on-diff` / `--update-baseline`
- `--store ios,play` (App Store & Google Play sizes into `build/screen_catalog/store/`)
- `--images auto|off|fetch` (offline fixtures/placeholders by default)

## Limits to state when reporting

A render is from `flutter_tester`, not a phone capture:
- Platform views (`GoogleMap`, `WebView`, camera, video, Rive, fragment shaders)
  render as labelled or generated stand-ins (`media` array records provenance).
- Plugin channels without test fakes receive empty replies (`manifest.json`
  lists answered channels).
- Native gestures, OS permissions, authenticated backend flows, and Impeller
  rasterization still require device/emulator verification. Say "rendered in
  flutter test", not "verified on device".
