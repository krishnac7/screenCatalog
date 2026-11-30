<!-- Paste into AGENTS.md (or CLAUDE.md, .cursorrules, GEMINI.md) of a Flutter project that has screen_catalog as a dev dependency. -->

## Seeing the UI you changed

After changing any widget, screen, theme or copy, render it and look at the
result before saying the work is done:

```sh
dart run screen_catalog --changed --json        # only screens your diff can reach
dart run screen_catalog <screen> --state all --json
```

- The command prints one JSON object. Open each `frames[].file` (a PNG) and
  check it. `contact_sheet` is every frame on one image.
- Exit codes: 0 ok; 1 a frame has `errors`; 3 nothing to render (fix the
  catalog or the filter); 5 the catalog does not compile.
- `warnings` containing "overflowed" are layout overflows: fix them.
- Screens and states are listed in `test/screen_catalog.dart`
  (`dart run screen_catalog --list`). Add a screen or state there when you add
  one to the app.
- These are renders from `flutter test`, not a device. Maps, video, camera and
  plugins do not appear. Do not claim a build works on a phone from them.
