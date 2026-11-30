/// Process entry shared by [bin/screen_catalog.dart] and [bin/sc.dart].
library;

import 'dart:io';

import 'cli.dart';

/// Runs [runCli] and sets [exitCode] for [bin/screen_catalog.dart] and [bin/sc.dart].
Future<void> runScreenCatalogExecutable(List<String> args) async {
  exitCode = await runCli(args);
}
