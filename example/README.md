# Example: Plot Journal

A small garden journal used to demonstrate `screen_catalog`. Six screens
(a list, a bottom sheet, tabs, a form, settings, a welcome page), light and
dark themes, and four data states: default, empty, long text and offline.

```sh
flutter pub get
dart run screen_catalog                       # 12 frames
dart run screen_catalog --state all --frame   # 48 frames with device frames
dart run screen_catalog home bed new-entry --store ios,play --locale en-US,de
```

The catalog is [`test/screen_catalog.dart`](test/screen_catalog.dart). States
are swapped by wrapping the app in a `GardenScope` with a different
repository, the same way a widget test would.

The app has no platform folders. To run it on a device, run `flutter create .`
in this directory first.
