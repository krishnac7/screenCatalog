#!/usr/bin/env bash
# Source-only isolated fixture checks; cached dependencies only.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 - "$root" <<'PY'
import json, pathlib, shutil, subprocess, sys, tempfile
root = pathlib.Path(sys.argv[1])
failures = []
rows = []
with tempfile.TemporaryDirectory(prefix='screen_catalog_fixtures_') as tmp:
    clone = pathlib.Path(tmp) / 'package'
    shutil.copytree(root, clone, ignore=shutil.ignore_patterns('.git', '.dart_tool', 'build', 'pubspec.lock'))
    for fixture in sorted((clone / 'fixtures').iterdir()):
        if not (fixture / 'pubspec.yaml').exists():
            continue
        get = subprocess.run(['flutter', 'pub', 'get', '--offline'], cwd=fixture, capture_output=True, text=True)
        if get.returncode:
            failures.append(f'{fixture.name}: cached dependencies unavailable')
            continue
        run = subprocess.run(['dart', 'run', 'screen_catalog', '--json'], cwd=fixture, capture_output=True, text=True)
        try:
            data = json.loads(run.stdout.strip().splitlines()[-1])
            expected = 1 if fixture.name == 'get_it' else 0
            if run.returncode != expected or data.get('exit_code') != expected or not data.get('frames'):
                failures.append(f'{fixture.name}: unexpected result {run.returncode}')
            rows.append(f"| {fixture.name} | {run.returncode} | {len(data.get('frames', []))} |")
        except (ValueError, IndexError):
            failures.append(f'{fixture.name}: no JSON result')
    report = '# Isolated fixture verification\n\n| Fixture | Exit | Frames |\n|---|---|---|\n' + '\n'.join(rows) + '\n'
    (root / 'build').mkdir(exist_ok=True)
    (root / 'build' / 'fixture_verification.md').write_text(report)
    print(report)
for failure in failures:
    print(failure, file=sys.stderr)
sys.exit(bool(failures))
PY
