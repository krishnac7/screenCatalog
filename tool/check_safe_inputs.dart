// Dependency-free checks; no Flutter process, network or rendering.
import 'dart:convert';
import 'dart:io';
import 'package:screen_catalog/src/cli.dart';
import 'package:screen_catalog/src/config.dart';
import 'package:screen_catalog/src/changed.dart';
import 'package:screen_catalog/src/output_safety.dart';
import 'package:screen_catalog/src/shard.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

void rejects(void Function() operation) {
  try {
    operation();
  } on FormatException {
    return;
  }
  throw StateError('expected validation error');
}

Future<void> main() async {
  final temp = Directory.systemTemp.createTempSync('sc_input_checks_');
  try {
    final owned = '${temp.path}/output with spaces';
    prepareOutput(owned);
    prepareOutput(owned);
    final user = Directory('${temp.path}/existing')..createSync();
    final note = File('${user.path}/notes.txt')..writeAsStringSync('keep');
    var refused = false;
    try {
      prepareOutput(user.path);
    } on FileSystemException {
      refused = true;
    }
    check(refused && note.readAsStringSync() == 'keep',
        'preserve unowned output');
    check(pathsOverlap(owned, '$owned/frames'), 'baseline overlap');
    check(!pathsOverlap(owned, '${temp.path}/baseline'), 'separate baseline');
    final cfg = configFrom(
        parseArgs(['--out', owned, '--text-scale', '1.3', '--jobs', '2']));
    check(cfg.out == owned && cfg.textScales.single == 1.3, 'normal arguments');
    rejects(() => parseArgs(['--out', '--json']));
    rejects(() => configFrom(parseArgs(['--text-scale', 'NaN'])));
    rejects(() => configFrom(parseArgs(['--threshold', 'Infinity'])));
    rejects(() => configFrom(parseArgs(['--fail-on-diff'])));
    rejects(() => resolveJobs('17', frames: 1, cores: 4));
    check(resolveJobs('auto', frames: 1000, cores: 128) == 16, 'job bound');
    final output = StringBuffer();
    final code = await runCli(['--out', '--json'], out: output);
    check(
        code == ExitCodes.usage &&
            (jsonDecode('$output') as Map)['ok'] == false,
        'JSON usage error');
    final source = Directory('${temp.path}/lib')..createSync();
    File('${source.path}/main.dart').writeAsStringSync(
        "import 'base.dart' if (dart.library.io) 'native.dart';");
    check(
        importClosure(temp.path, 'lib/main.dart', '')
            .contains('lib/native.dart'),
        'conditional import');
    check(kToolVersion == '0.2.1', 'version');
    stdout.writeln(
        'PASS: normal argv, validation, bounded jobs, output ownership, baseline separation, JSON errors, conditional imports, version');
  } finally {
    temp.deleteSync(recursive: true);
  }
}
