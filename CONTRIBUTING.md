# Contributing

Bug reports with a failing picture are the most useful contribution. Attach
`manifest.json` and the frame; say which Flutter version and OS.

## Working on the package

```sh
flutter pub get --offline
dart format --output=none --set-exit-if-changed .
flutter analyze --no-pub
flutter test --no-pub --exclude-tags e2e     # about 20 s
flutter test --no-pub --tags e2e             # runs the CLI on example/, about 1 min
cd example && dart run screen_catalog --state all --frame
tool/run_fixtures.sh                # first-run behaviour on eight app shapes, writes build/fixture_verification.md from an isolated source copy
```

All four checks run in CI and must pass.

## Rules for changes

- No new dependencies. The package depends on the Flutter SDK only; that is a
  feature. Drawing is done with `dart:ui`, parsing by hand.
- The command line tool (`lib/src/cli.dart` and what it imports) must stay free
  of Flutter imports so that `dart run` can start it.
- Fail closed. A run that renders nothing, or cannot tell whether it rendered
  the right screen, must say so and exit non-zero.
- An error in the app under test is data, not a crash: record it on the frame.
- Every user-visible limit goes in the README's Limits section in the same
  change.
- New behaviour needs a test. A fix needs a test that failed before it.
- Store sizes change. A change to `lib/src/stores.dart` must name the official
  page and the date it was read.

## Releases

Update `CHANGELOG.md` and the version in `pubspec.yaml` and
`lib/src/config.dart`, run `dart pub publish --dry-run`, tag `vX.Y.Z`.
