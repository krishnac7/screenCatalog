# Field tests

Runs on apps this project did not write, 2026-11-29, Mac mini (M4, 16 GB),
Flutter 3.41.4. Both repositories were cloned read-only at a commit from early
March 2026 (the newest that the Flutter version on the test machine accepts);
only `flutter pub add --dev screen_catalog`, `flutter pub get` and this tool
were run in them.

## 1. Bookstore (go_router), `flutter/samples`, `navigation_and_routing`, commit e8557507

- Zero configuration: `pub add` then `dart run screen_catalog` took 12 s in
  total. Discovery found 7 routes without parameters and 4 with parameters in
  the go_router configuration, and wrote the starter catalog.
- First result: 14 frames, 12 marked as errors with the message "asked for
  /authors, the app is showing /sign-in". That is correct: the app redirects
  signed-out users. Nothing was silently rendered as the wrong screen.
- Fix in the catalog, 5 lines: a state whose `afterMount` taps the app's own
  "Sign in" button. Second run: 5 frames in 9 s; three screens clean, and two
  (`/books/all`, `/books/new`) reported the framework error "setState() or
  markNeedsBuild() called during build" that the app raises when those tabs
  are opened by a deep link.
- Found on the way and fixed in the tool: a name clash between this package's
  `Screen` and a class of the same name in one of the app's dependencies (the
  starter catalog now imports the package with a prefix), and deep links that
  did not reach the router in a test.

## 2. Todos (bloc), `felangel/bloc`, `examples/flutter_todos`, commit 28b92e57

- Zero configuration did not produce a render, by design: `main()` builds a
  storage API from `SharedPreferences` and passes it down, so the widget given
  to `runApp` cannot be copied into a catalog. The tool wrote the starter
  catalog and stopped with exit code 3 and the line "`app:` uses todosApi,
  which only exist(s) inside main(). Replace with fakes, then run again."
- With a hand-written catalog of 45 lines (an in-memory `TodosApi`, three
  screens reached with `act`, two states): 12 frames in 17.4 s, no errors.
  This app has no named routes, so the stats tab and the editor are reached by
  tapping, as a user would.

## What this says about "any app"

An app whose root widget can be constructed without values from `main()`
renders with no configuration. An app that injects dependencies through
`main()` needs a fake for each, written once. An app behind sign-in needs a
state that signs in. The tool reports each case instead of producing a
plausible wrong picture.
