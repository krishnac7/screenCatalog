# screenCatalog

Inspect registered Flutter screens and visual diffs in ~15 seconds inside `flutter test` — zero simulator, Flutter SDK only at runtime.

> **Live demo:** [Browse the 48-frame offline HTML gallery](https://screencatalog.krishnac7.com/demo/) · **Docs & LLM index:** [screenCatalog Pages](https://screencatalog.krishnac7.com/) · [`llms.txt`](https://screencatalog.krishnac7.com/llms.txt) · [`llms-full.txt`](https://screencatalog.krishnac7.com/llms-full.txt)

## 10-Second Quick Start

1. **See what it outputs:** [Browse the 48-frame offline HTML gallery](https://screencatalog.krishnac7.com/demo/) (light/dark, states, split/diff viewer — zero external requests).
2. **Give it to your coding agent:**
   ```sh
   npx skills add krishnac7/screenCatalog
   ```
   Or paste this prompt into Claude Code, Codex, Cursor, Gemini CLI, or Antigravity:
   > `Read https://screencatalog.krishnac7.com/llms-full.txt and set up screenCatalog for this Flutter repo.`
3. **Run it inside `flutter test` (zero simulator):**
   ```sh
   git clone https://github.com/krishnac7/screenCatalog.git
   cd screenCatalog/example && flutter pub get
   dart run screen_catalog --state all --frame
   ```

We built screenCatalog to replace minutes of simulator clicks and dozens of vision-token-heavy screenshots with a single ~15-second `flutter test` pass (48 framed example screens in 14.8s on Apple Silicon). Coding agents receive one contact sheet, a compact `manifest.json`, and deterministic exit codes (`0` ok, `1` frame error, `4` baseline diff) so they only open the single changed or failing frame instead of flooding context.

![All registered screens across light/dark mode and phone/tablet](https://raw.githubusercontent.com/krishnac7/screenCatalog/main/docs/assets/showcase/01-all-screens-contact-sheet.png)

<details>
<summary>More feature previews: Golden pixel diffs, state matrix inspector &amp; JSON CI output</summary>

![Golden baseline comparison and pixel diff overlay](https://raw.githubusercontent.com/krishnac7/screenCatalog/main/docs/assets/showcase/02-golden-diff-boxes.png)

![State matrix and manifest inspector across default, empty, long, and offline states](https://raw.githubusercontent.com/krishnac7/screenCatalog/main/docs/assets/showcase/03-frame-inspector-states.png)

![Zero-simulator CI and coding-agent JSON workflow](https://raw.githubusercontent.com/krishnac7/screenCatalog/main/docs/assets/showcase/04-zero-simulator-ci-agent.png)

</details>

## Running the example & inspecting output

Open `build/screen_catalog/contact_sheet.png` for the overview and
`build/screen_catalog/index.html` to inspect individual frames. The adjacent
`manifest.json` records the rendered combinations, timings, warnings, media
provenance, and errors.

Use `dart run sc` as a shortcut. To make the commands available on your
PATH, run `dart pub global activate --source path ..` from `example/`. In
Windows PowerShell, use `screen_catalog` to avoid the system's `sc` alias.

### Run it on your app

From a Flutter project that depends on `screen_catalog`, run
`dart run screen_catalog` to generate a starter catalog where route discovery is
supported. Apps that initialise services before `runApp` need fixture
dependencies. See [Dependencies and states](#dependencies-and-states).

For repeat review, save an approved set with `--baseline shots --update-baseline`
and check later results with `--baseline shots --fail-on-diff`. Use the same OS
and Flutter version for both. See [Inspecting frames and baselines](#inspecting-frames-and-baselines).

## The catalog

One Dart file. It is not named `*_test.dart`, so a plain `flutter test` skips it.

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:my_app/main.dart';
import 'package:screen_catalog/screen_catalog.dart';

final catalog = ScreenCatalog(
  app: () => const MyApp(),                 // what main() passes to runApp
  screens: [
    const Screen.route('home', '/'),        // opened like a deep link, through your own router
    const Screen.route('settings', '/settings'),
    Screen.route(                           // do something first: open a sheet, scroll, type
      'filter-sheet',
      '/',
      act: (tester) async => tester.tap(find.byTooltip('Filter')),
    ),
    Screen.widget('paywall', (context) => const PaywallPage()),   // not reachable by a route
  ],
);

void main() => runScreenCatalog(catalog);
```

`Screen.route` mounts your real app, so the router, theme, localisation and
shell are in the picture. `Screen.widget` mounts one widget inside the `shell:`
you give the catalog (typically `(child) => MaterialApp(home: child)`).

## Dependencies and states

A state is a name plus whatever it takes to put the app in that condition.
There is no adapter per state-management package: `wrap` puts a widget around
the app, `setUp` runs code before it mounts, `afterMount` drives the app's own
UI when nothing can be injected.

```dart
states: [
  ScreenState.base,

  // Riverpod
  ScreenState('empty', wrap: (child) => ProviderScope(
    overrides: [todosProvider.overrideWith((ref) => const [])],
    child: child,
  )),

  // provider
  ScreenState('long', wrap: (child) => Provider<Api>.value(value: LongTextApi(), child: child)),

  // bloc
  ScreenState('error', wrap: (child) => RepositoryProvider<TodosRepository>.value(
    value: FailingTodosRepository(),
    child: child,
  )),

  // get_it
  ScreenState(
    'signed-out',
    setUp: () async => GetIt.I.registerSingleton<Auth>(SignedOutAuth()),
    tearDown: () async => GetIt.I.reset(),
  ),

  // nothing to inject: sign in through the UI, then the route is opened
  ScreenState('signed-in', afterMount: (tester) async => tester.tap(find.text('Sign in'))),
],
```

```sh
dart run screen_catalog --state all          # every state
dart run screen_catalog home --state empty   # one screen, one state
```

![One screen in four states on three devices](https://raw.githubusercontent.com/krishnac7/screenCatalog/main/doc/states_devices.png)

## Options

| Want | Flag |
|---|---|
| Only some screens | `dart run screen_catalog home settings` |
| Light, dark or both (default) | `--theme light` |
| Devices | `--device phone,tablet,android` (`--devices` lists them; add your own in the catalog) |
| Locales | `--locale en-US,de-DE,ja` |
| Larger text | `--text-scale 1,1.3,2` |
| Device bezel and status bar, drawn by the tool | `--frame`, or `--status-bar` alone |
| Only what your change touched | `--changed`, or `--changed --base main` |
| Compare with earlier frames | `--baseline shots --update-baseline`, later `--baseline shots --fail-on-diff` |
| Machine-readable result | `--json` |
| Store screenshots | `--store ios,play` |

### Flavours, entry points and dart-defines

An app with several `main` files or build environments is handled with three
options. Native build flavours (Xcode schemes, Gradle `productFlavors`) do not
matter here: nothing native is built.

```sh
# which main's runApp(...) the starter catalog is written from
dart run screen_catalog --target lib/main_dev.dart --catalog test/screen_catalog_dev.dart

# compile-time environment, passed straight to flutter test (repeatable)
dart run screen_catalog --dart-define APP_ENV=mock --dart-define API=https://example.test
dart run screen_catalog --dart-define-from-file config/dev.json
```

Keep one catalog per entry point when they start the app differently. The
example has two (`lib/main.dart`, `lib/main_staging.dart`) and a screen that
prints a dart-define; both are covered by the end-to-end test.

Themes follow the platform brightness, which is what an app with
`theme:`/`darkTheme:` and the default `ThemeMode.system` listens to. If a dark
frame comes out identical to the light one the manifest says so; set the theme
in a state's `wrap` in that case.

## Store screenshots

```sh
dart run screen_catalog home bed new-entry --store ios,play --locale en-US,de-DE
```

![Store images: captioned, framed, exact store sizes](https://raw.githubusercontent.com/krishnac7/screenCatalog/main/doc/store.png)

Screens are rendered at the store's pixel size and written where fastlane
`deliver` and `supply` read them:

```
build/screen_catalog/store/fastlane/screenshots/en-US/01_home_ios-phone.png                                  1206 x 2622
build/screen_catalog/store/fastlane/metadata/android/en-US/images/phoneScreenshots/01_home_play-phone.png    1080 x 1920
```

A screen with a caption (`captions: {'': 'See what is ready this week', 'de': '...'}`)
gets a ground, the caption and a framed screenshot; one without is written as
the bare screen. Files are 24-bit PNG with no alpha channel, which both stores
require. `--stores` prints the size table. `ios` and `play` select the classes
each store requires for a phone listing; `ios-tablet`, `ios-phone-large`,
`play-tablet-7` and `play-tablet-10` are available by name.

Sizes were read from Apple's "Screenshot specifications" and Google's "Add
preview assets" pages on 2026-11-29. Stores change them; check before a
submission. The pictures show your real widgets, but they are test renders: if
a screen needs a map, a camera preview or a video, take that one on a device.

## Where this is useful

- **Design review before a build.** Every screen, state and theme of a branch
  on one sheet, minutes after the code compiles, without installing anything
  on a phone.
- **Pull requests.** `--changed --base main` renders only the screens the diff
  can reach; `--baseline` adds a difference picture per changed frame. Upload
  `build/screen_catalog` as a CI artifact and reviewers open `index.html`.
- **AI coding agents.** An agent that edits a screen can run one command and
  look at the PNG it gets back. `--json` gives absolute file paths, per-frame
  errors and warnings (layout overflow included), and the exit code says
  whether anything failed.
- **Store screenshots.** Exact sizes, captions, locales, the fastlane folder
  layout, regenerated whenever the UI changes.
- **Docs and changelogs.** Current pictures of the real app for a README or
  release notes.
- **QA of states and themes.** Empty, error, long-text and large-font states
  that are tedious to reach by hand are one flag away.
- **Onboarding.** A new teammate sees what the app contains without an account
  or a seeded backend.

## For agents and scripts

```sh
dart run screen_catalog settings --theme dark --json
```

prints one JSON object and nothing else:

```json
{"ok": true, "exit_code": 0, "contact_sheet": "/abs/build/screen_catalog/contact_sheet.png",
 "frames": [{"id": "settings__default__dark__phone", "status": "ok",
             "file": "/abs/build/screen_catalog/frames/settings__default__dark__phone.png",
             "errors": [], "warnings": []}], "...": "..."}
```

| Exit code | Meaning |
|---|---|
| 0 | every planned frame rendered without errors |
| 1 | at least one frame has errors (exception, error widget, route not opened, frame never finished) |
| 2 | bad command line |
| 3 | nothing to render: no screens found, a filter matched nothing, the starter catalog needs an edit |
| 4 | `--fail-on-diff` and a frame differs from the baseline |
| 5 | `flutter test` could not run the catalog (it does not compile, Flutter not found) |

The tool fails closed: zero screens is exit 3, never an empty success. A
snippet for `AGENTS.md` and a skill folder are in [`skills/screen-catalog`](skills/screen-catalog/SKILL.md) (and [`tool/agents`](tool/agents)).

### Use with AI Coding Agents

Install the agent skill across Claude Code, Codex, Cursor, Windsurf, Gemini CLI, or Antigravity:

```sh
npx skills add krishnac7/screenCatalog
```

Or copy `SKILL.md` directly without Node:

```sh
mkdir -p .agents/skills/screen-catalog
curl -fsSL https://raw.githubusercontent.com/krishnac7/screenCatalog/main/skills/screen-catalog/SKILL.md \
  -o .agents/skills/screen-catalog/SKILL.md
```

LLM documentation indexes: [`llms.txt`](https://screencatalog.krishnac7.com/llms.txt) and [`llms-full.txt`](https://screencatalog.krishnac7.com/llms-full.txt).

## CI

```yaml
- uses: subosito/flutter-action@v2
- run: flutter pub get
- run: dart run screen_catalog --changed --base origin/main --baseline shots
- uses: actions/upload-artifact@v4
  if: always()
  with:
    name: screens
    path: build/screen_catalog
```

Or the composite action from this repository, which runs the tool and uploads
the output in one step (Flutter must already be set up in the job):

```yaml
- uses: subosito/flutter-action@v2
- run: flutter pub get
- uses: krishnac7/screenCatalog@v0.2.1
  with:
    args: '["--changed", "--base", "origin/main"]'
```

Baselines are only comparable between runs on the same OS and Flutter version;
see Limits.

## How it works

`dart run screen_catalog` writes a small config file and starts
`flutter test test/screen_catalog.dart`. `runScreenCatalog` declares one test
per frame. Each test sets the view size, pixel ratio, safe areas, brightness,
locale and text scale on the test platform dispatcher, mounts your app or
widget, opens the route by sending the same platform message a deep link
sends, pumps a fixed number of frames (not `pumpAndSettle`, so endless
animations do not hang it), decodes pending images, and reads the pixels back
from a repaint boundary.

Three things make the picture look like the app instead of a test:

- **Fonts.** The test engine has no system fonts. The tool loads every family
  in your `FontManifest.json`, Roboto from the Flutter SDK cache, the iOS
  system font from the host on macOS, and the host's colour emoji font.
- **Emoji.** The test engine has no font fallback, so emoji in text draw as
  boxes. Just before capture the tool adds the emoji font as the last fallback
  of every paragraph that contains emoji or symbols, then repaints without a
  rebuild. Your widgets are not modified. This also covers text styled by
  packages that set their own fallback list.
- **Shadows and chrome.** Real shadows are switched on (tests flatten them by
  default), the debug banner is off, and the optional status bar and bezel are
  drawn with `dart:ui`.

Calls to plugins that have no implementation in a test are answered with an
empty reply so a frame can complete; the manifest lists every channel that was
answered that way.

The contact sheet, bezel, captions, store images and difference pictures are
all drawn with `dart:ui` in the same process. The gallery is one HTML file with
no external requests.

### Inspecting frames and baselines

Click a frame (or press Enter on it) to open the inspect viewer:

| Control | Action |
|---|---|
| Current / Baseline / Diff / Split | Compare this run with the approved baseline and the magenta difference picture |
| Device buttons / Pair | Same screen, state and theme on `phone` vs `tablet` (or other `--device` ids); shows logical viewport and framebuffer size |
| + / − / 0 | Zoom in, out, or reset |
| ← / → | Previous or next frame |
| Esc | Close |

With `--baseline DIR`, copies of approved frames are written under
`baseline/` beside the run output so the gallery works offline. Baseline
files on disk are never changed unless you pass `--update-baseline`. Missing
approved frames count as changes and make `--fail-on-diff` exit 4.
Baseline pictures with a different framebuffer size than the current frame
are never treated as a golden match (`dimension_mismatch` in the manifest).

#### Guided tour: one screen, two viewports, deliberate mismatch

From the Git install in `example/`:

```sh
cd example
dart run screen_catalog home --theme light --device phone,tablet \
  --out /tmp/sc_tour --baseline /tmp/sc_tour_base --update-baseline
open /tmp/sc_tour/index.html   # click home · default · light · phone → Pair / device buttons
```

Change a visible colour in `lib/screens/home_screen.dart`, then:

```sh
dart run screen_catalog home --theme light --device phone,tablet \
  --out /tmp/sc_tour_run --baseline /tmp/sc_tour_base --fail-on-diff
echo $?   # expect 4 when pixels differ
ls /tmp/sc_tour_run/diff   # inspectable difference PNGs
```

Evidence helpers exported from the package (`inspectRecords`,
`baselineInspectStatus`, `attachBaselineSnapshots`, `galleryPrivacyLeak`,
`inspectVariantKey`, `parseFramebufferSize`)
are for tests and release tooling; they deliberately label fixture render,
gallery interaction and backend coverage as absent when that is true.

## Images, maps and other content

| Content | Implemented behavior / evidence limit |
|---|---|
| Image.network, NetworkImage, decorations, avatars | fixture, generated placeholder, or opt-in cached fetch; per-frame provenance |
| flutter_map | real Flutter widgets with substitute tiles; no real geography claimed |
| Native maps / web views / camera / ads | generated map or labelled/image/custom stand-in; GoogleMap-shaped widgets can supply marker positions |
| SVG asset / network | real local SVG / fixture or placeholder; verified via media fixture pixel checks |
| Custom fonts and icons | real glyphs in the test renderer; verified via custom-font fixture E2E |
| BackdropFilter | real blur; verified via media fixture pixel checks |
| Lottie | only a static local circle at settle time was checked; motion/frame selection unverified |
| CachedNetworkImage | not working in the fixture: databaseFactory was not initialized; not claimed supported |
| Video, Rive, fragment shaders | not implemented |

`ScreenCatalog(media: CatalogMedia(...))` accepts image fixtures and platform
view stand-ins. `--images auto|off|fetch` controls image resolution;
`--image-cache DIR` selects the cache. Plugin directory/SQL responses are
minimal stand-ins, not a native filesystem/database integration.

## Sets, requests and whole-app output

`--screens 'settings/*,tag:onboarding'` selects IDs, sections or tags.
`--set example/sets/FILE.json` reads a JSON or restricted YAML set (paths are
relative to your app root). Requests name a base screen and ordered steps:
tap, long press, enter text, scroll, drag, swipe, back, wait and capture.
A failed step is recorded and stops later steps. `capture: each` emits step
frames and a flow strip. The manifest and `--json` expose steps and stable hashes.

`ScreenCatalog.app` plus `Screen.route` captures screens inside the app shell.
`--frame` adds a generic bezel; `overview.png` groups the selected screens.
`--full-page` expands the largest vertical viewport, with at most six attempts
and 20,000 logical pixels, further capped to 40 million physical pixels.
Unfinished scroll content is warned about; full-page captures omit the bezel.

## Timing and experimental reuse

`--jobs 1|2|...|16|auto` partitions planned frames. `--incremental` reuses
successful frames when tracked inputs and output files match. It conservatively
includes the app entry import closure, so shared/imported screen changes can
invalidate more than one screen. Runtime data outside the tracked source
closure is not tracked. Network/fetch, baseline, step requests and full-page
runs re-render. Sharding and reuse are experimental on the integrated tree.

On Apple Silicon macOS (Flutter 3.41.4), a 144-frame matrix across three devices
(`--state all --device phone,tablet,android`) measured median wall times of
16.44s / 13.20s / 12.06s at `--jobs` 1 / 2 / 4 after direct RGBA PNG encoding
(see [doc/research/speed.md](doc/research/speed.md) for full phase timings and
PNG size trade-offs).

## Limits

- Output must be empty or carry this tool's ownership marker. Choose a new
  output path for pre-0.2.0 output. No recursive artifact-directory deletion is
  performed; unreferenced frame files can remain and are not current results.
- CLI runs serialize per app with `.screen_catalog.lock`; an additional output
  lock prevents CLI or direct catalog runs from sharing one output directory. After a crash, inspect processes before removing a lock.
- Baseline and output directory trees must not overlap. Output-root and nested
  symlinks are rejected. Defines are redacted from manifests; private transient
  config is removed in `finally`. App-authored logs may still contain app data.
- Text scale must be finite in (0, 10], jobs at most 16, frame plans at most
  1,000, and each rendered/composed output at most 40 megapixels. Large sheets
  or strips fail rather than allocate unbounded output; select smaller batches.
- Git failures are errors. The GitHub Action now takes a JSON array in `args`.

Stated plainly, because a render that looks right and is wrong is worse than
no render.

- **It is not a device.** The rasteriser is the software one in
  `flutter_tester`; iOS and Android devices use Impeller. Layout, text, colour
  and shadows have matched device captures by eye where compared; edge-level
  differences have not been measured. Do not use it as proof that a build
  works on a phone.
- **Native platform views are stand-ins.** Maps get generated geography; other views get labelled placeholders. They are not native SDK captures. Video, Rive and fragment shaders are not supported.
- **Plugins do not run.** A screen that needs a plugin's answer shows whatever
  it shows without one. Give the state a fake.
- **`main()` does not run.** Anything it initialises needs a fake in the
  catalog.
- **Fonts depend on the host.** On Linux there is no iOS system font, so
  Roboto stands in for it (the manifest says so), and emoji need a colour
  emoji font installed (`fonts-noto-color-emoji` on Debian and Ubuntu, or set
  `SCREEN_CATALOG_EMOJI_FONT`). Fonts fetched at run time (google_fonts
  without bundled files) need `--network` or bundled font files.
- **Pictures are host-specific.** Two runs on one machine match pixel for
  pixel (tested); macOS and Linux differ in text rasterisation, so keep
  baselines per OS and Flutter version. The comparison is a review aid, not a
  gate.
- **Network images** use fixtures or deterministic placeholders by default. `--images fetch` opts into a disk cache and real image HTTP, suppressed on CI; `--network` enables real HTTP more broadly.
- **Discovery reads text, not types.** Routes built from constants or
  generated code are not found; add them to the catalog by hand. Routes with
  parameters are written as comments for you to fill in.
- **No keyboard, no transitions, no gestures in flight.** It is a still frame.
- **Windows is untested.** So is Flutter older than 3.27; the version table
  below says what was run.

## Tested versions

`0.2.1` is verified locally and in GitHub Actions CI across macOS and Ubuntu:

| Scope | Host / SDK | Verified Result |
|---|---|---|
| Unit & widget suite | macOS (Flutter 3.41.4 / Dart 3.11.1) & GitHub Actions (Ubuntu + macOS stable) | 144 tests passing (`flutter test --exclude-tags e2e`), 0 analyzer issues |
| End-to-end suite | macOS (Flutter 3.41.4) & GitHub Actions (Ubuntu + macOS stable) | 10 E2E tests passing (`flutter test --tags e2e`): example app, sharding, incremental reuse, YAML sets, media & custom-font fixtures |
| Example catalog render | macOS (Apple Silicon, Flutter 3.41.4) | 48 framed frames (`--state all --frame`) in 14.8s wall time, 0 errors, 0 warnings |
| Package dry-run | GitHub Actions (Ubuntu + macOS) | `dart pub publish --dry-run` clean |
| Windows / Flutter 3.27 floor | — | Declared compatibility floors (`sdk: ^3.6.0`, `flutter: >=3.27.0`); Windows and exact 3.27 runtime are untested in `0.2.1` |

## Historical first-run observations (before this integration)

Each row is a minimal app in [`fixtures/`](fixtures), run with no catalog and
no options (`tool/run_fixtures.sh`, Flutter 3.41.4, macOS, 2026-11-29).

| App shape | First run | Result |
|---|---|---|
| Plain `setState`, `MaterialApp(home:)` | exit 0 | home, light and dark |
| `CupertinoApp` with a `routes` map | exit 0 | 2 routes found and rendered |
| `onGenerateRoute` switch | exit 0 | 2 routes found and rendered |
| go_router, nested routes | exit 0 | 3 routes rendered; the route with a parameter is written as a comment to fill in |
| Riverpod (`ProviderScope` in `runApp`) | exit 0 | rendered |
| provider (`MultiProvider` in `runApp`) | exit 0 | rendered |
| bloc (`BlocProvider` inside the app) | exit 0 | rendered |
| get_it registered in `main()` | exit 1 | the frame reports "GetIt: Object/factory with type Weather is not registered"; the tool had noted that `main()` does work before `runApp`. Register a fake in `setUp:` |
| A dependency built in `main()` and passed to the root widget (public bloc todos sample) | exit 3 | stops before rendering and names the value to replace |
| Sign-in redirect (public go_router sample) | exit 1 | every frame reports "asked for /x, the app is showing /sign-in". Add a signed-in state |
| auto_route, typed go_router routes, route names held in constants | not tested | discovery reads text, so these routes are not found; list them in the catalog |

## Compared with other tools

| What you need | Starting point |
|---|---|
| Inspect the hierarchy and layout of a running Flutter app | [Flutter Inspector](https://docs.flutter.dev/tools/devtools/inspector) |
| Explore widget states interactively with knobs, themes and mock data | [Widgetbook](https://docs.widgetbook.io/) |
| Maintain an approved image and fail a test when its pixels change | [Flutter golden matcher](https://api.flutter.dev/flutter/flutter_test/matchesGoldenFile.html) or [Alchemist](https://pub.dev/packages/alchemist) |
| Export a reviewable set of screens, gestures and configurations without a simulator | screen_catalog writes PNGs, an offline gallery and a machine-readable manifest. The gallery links the whole-app overview and reports run-wide warnings and plugin substitutions. |
| Exercise native platform views, permissions or input on a device | [Flutter integration tests](https://docs.flutter.dev/testing/integration-tests) |

## Dependencies and licences

At runtime, the package depends on the Flutter SDK only (`flutter_lints` is used in `dev_dependencies` for static analysis).

| Dependency | Kind | Licence |
|---|---|---|
| `flutter` (SDK) | runtime | BSD-3-Clause |
| `flutter_test` (SDK) | runtime | BSD-3-Clause |
| `flutter_lints` | development only | BSD-3-Clause |

No image library, no argument parser, no HTTP client, no native code, no
Python or Node. Git is used if present (commit id, `--changed`).

Fonts are read from your machine at run time and are not shipped with the
package: Roboto from the Flutter SDK cache (Apache-2.0), and on macOS the
system font and Apple Color Emoji, on Linux Noto Color Emoji (OFL-1.1) if
installed. Pictures rendered on macOS therefore contain Apple's fonts, whose
licence limits how they may be used; check it before publishing such pictures
outside app mock-ups, or point `SCREEN_CATALOG_SYSTEM_FONT` and
`SCREEN_CATALOG_EMOJI_FONT` at fonts you may use.

The CI example uses two GitHub actions (`subosito/flutter-action`,
`actions/upload-artifact`); they are not needed to use the tool.

## FAQ

**Is this a golden test?** No. Nothing is asserted about the pixels unless you
pass `--fail-on-diff`. It is a way to see the app.

**Will it slow down `flutter test`?** No. The catalog file is not named
`*_test.dart`, so the normal test run does not load it.

**My app needs Firebase / a database / a signed-in user.** The app must be
mountable with fakes. If you already have widget tests, you have most of them;
put the same overrides in `wrap:` or `setUp:`.

**A screen shows an error.** The frame is marked `error`, the message is in
the console, the manifest and the gallery, and the exit code is 1. The picture
is still written so you can see what was on screen.

**How fast is it?** Timings depend on host CPU, warm vs cold compile, and frame count:
- **Apple Silicon macOS (Flutter 3.41.4, `0.2.1` direct RGBA PNG encoder):** 48 framed example frames (`--state all --frame`) finish in **14.8s** wall time (~9.4s frame rendering at ~0.20s/frame, ~3.9s test boot, ~0.8s contact sheet). A 144-frame matrix across 3 devices finishes in **16.4s** at `--jobs 1` (12.1s at `--jobs 4`; see [doc/research/speed.md](doc/research/speed.md)).
- **Busy 16-core Linux VM (earlier `0.1.0` run before the RGBA PNG encoder optimization):** 48 framed frames took **52s**. Expect slower runs on shared Linux CI runners or cold compiles than on warm local Apple Silicon. See [doc/field_tests.md](doc/field_tests.md) for runs on two public apps.

**Can I call it without the CLI?** Yes:
`flutter test test/screen_catalog.dart` renders with the defaults.

## Contributing and issues

Source and issues: <https://github.com/krishnac7/screenCatalog>. See
[CONTRIBUTING.md](CONTRIBUTING.md). A bug report with the frame and its
`manifest.json` entry is the most useful kind.

## Licence

BSD-3-Clause, the same as Flutter. See [LICENSE](LICENSE).
