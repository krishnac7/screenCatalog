// The Material library moved to package:material_ui after Flutter 3.47 and
// this import is deprecated there. It is kept so the file also builds on the
// older Flutter versions this package supports.
// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import 'data.dart';
import 'main.dart';

/// A second entry point, as an app with flavours has. It starts the same app
/// on a different data source.
///
///   dart run screen_catalog --target lib/main_staging.dart \
///       --catalog test/screen_catalog_staging.dart --dart-define PLOT_ENV=staging
void main() => runApp(
      const GardenScope(repository: LongTextGarden(), child: PlotJournalApp()),
    );
