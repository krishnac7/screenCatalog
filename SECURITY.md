# Security Policy

## Reporting a Vulnerability

Please report suspected security vulnerabilities privately through GitHub's
Private Vulnerability Reporting form:

<https://github.com/krishnac7/screenCatalog/security/advisories/new>

Do not open a public GitHub issue for unpatched security bugs or secret leaks.
There is no staffed 24/7 response SLA; reports are triaged by the maintainer on
a best-effort basis.

## Security Model and Scope

`screen_catalog` is a local developer and CI tool that drives `flutter test` on
the app and catalog file you provide:

- **Execution boundary:** Running a catalog compiles and executes your Dart app
  and `test/screen_catalog.dart` locally inside `flutter test`. Treat untrusted
  catalog files or third-party Flutter repositories with the same caution as
  running `flutter test`.
- **Network access:** Offline by default (`--images auto` uses registered
  fixtures or deterministic local placeholders). Real HTTP requests only occur
  when you explicitly opt in via `--images fetch` (suppressed in CI) or
  `--network`.
- **Manifests and defines:** `--dart-define` and `--dart-define-from-file`
  values are redacted from written `manifest.json` output, and transient config
  files are cleaned up in `finally`. App-authored stdout/stderr logs may still
  appear in captured output.
- **Filesystem boundaries:** Output-root and nested symlinks are rejected,
  baseline and output trees may not overlap, and output writes require an empty
  directory or an existing `screen_catalog` ownership marker.
- **No telemetry:** The package collects no analytics, crash reports, or usage
  telemetry.
