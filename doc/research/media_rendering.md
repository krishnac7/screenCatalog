# How other tools handle images, maps and other non-widget content

Read on 2026-11-29 from source, shallow clones at the commits listed at the
end. Nothing from these repositories was executed.

## Network images

| Tool | What it does | Source |
|---|---|---|
| golden_toolkit | Nothing for HTTP. `defaultPrimeAssets` walks `Image` and `DecoratedBox` elements and awaits `precacheImage` inside `tester.runAsync`, so asset and memory images are decoded before the golden is taken. | `packages/golden_toolkit/lib/src/testing_tools.dart:327-356` |
| alchemist | Same idea: `precacheImages` in `runAsync` over `Image`, `FadeInImage` and `DecoratedBox`. Nothing for HTTP. | `lib/src/pumps.dart:43-61` |
| flutter_test_goldens | `precacheImage` for its own gallery bitmaps; nothing for HTTP. | `lib/src/flutter/flutter_test_extensions.dart:85` |
| mocktail_image_network | `HttpOverrides.runZoned` with a mocked `HttpClient` (mocktail). Every request gets the same bytes: a 1x1 transparent PNG, or an empty SVG when the URL ends in `.svg`, or bytes from an `imageResolver(Uri)`. | `packages/mocktail_image_network/lib/src/mocktail_image_network.dart:50-178` |
| network_image_mock | Same shape with mockito; one fixed demo image and one fixed SVG. | `lib/src/network_image_mock.dart:9-126` |
| widgetbook | Runs the real app in a browser or device; not a headless renderer, so the question does not arise. | no `HttpOverrides` in `packages/*/lib` |

Take-aways: the HTTP override is the accepted seam and works for
`Image.network`, `NetworkImage` and everything built on `package:http`'s IO
client. Nobody sizes the answer, nobody varies it per URL, nobody offers a
fixture map or a cached real fetch, and all of them answer every URL with an
image even when the caller wanted JSON. The decode step (`precacheImage` in
`runAsync`) is common to all and already present here in `_primeImages`.

cached_network_image goes through flutter_cache_manager, which needs two
plugins before it reaches HTTP: `path_provider` (`getTemporaryDirectory`,
`lib/src/storage/file_system/file_system_io.dart:14`) and, on Android, iOS and
macOS hosts, `sqflite` (`lib/src/config/_config_io.dart:37-42`; other hosts use
a JSON file). In a test neither plugin is registered, which is why the mock
packages tell users to inject a custom cache manager. Answering those two
channels is the only way to make it work without app changes.

## Fonts

golden_toolkit (`src/font_loader.dart:20-60`) and alchemist
(`src/golden_test.dart:40`) read `FontManifest.json` from the root bundle and
load each family with `FontLoader`, renaming `packages/x/Family` entries.
flutter_test_goldens ships a copy of that loader. This package already does
the same and adds Roboto, the iOS system font and an emoji fallback.
alchemist's CI mode replaces text with blocks (`obscureText`) to hide
host differences; not wanted here, since the output is for people.

## Maps and platform views

None of the tools paints anything for a platform view. flutter_map is plain
widgets; its `NetworkTileProvider` builds a `RetryClient(Client())`
(`lib/src/layer/tile_layer/tile_provider/network/tile_provider.dart:36-42`),
so tiles go through `dart:io` `HttpClient` and the same override answers them.
Markers and polylines are ordinary widgets and paint for real.
google_maps_flutter and mapbox draw in a native view; only the Dart widget's
properties (camera, markers) are visible to a test.

## What this package will do differently

1. One HTTP resolver with a fixture map, a URL-seeded placeholder sized from
   hints in the URL, and an opt-in cached fetch; non-image requests keep
   failing as before.
2. A stand-in painted into the layer tree where the platform view would be,
   so widgets above it stay above it, with a label, a user picture or a
   generated map drawing.
3. Marker pins read from the map widget by shape, without depending on the
   plugin.

## Commits read

alchemist b13af25, flutter_cache_manager 0781a72, cached_network_image
123b1a0, flutter_glove_box (golden_toolkit) 76e9745, flutter_map 2461d1e,
flutter_test_goldens 81737fa, mocktail d6a96e1, network_image_mock 556506d,
widgetbook f85885e.
