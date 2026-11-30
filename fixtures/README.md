# Fixtures

Minimal apps, one per common shape (state management, router, widget set),
used to check what the first run does with no configuration:
`tool/run_fixtures.sh` runs `dart run screen_catalog --json` in each and writes
`doc/compatibility.md`. They are not part of the published package.
