// A second catalog for content that needs the network or a native view.
// Run from this directory:
//
//   dart run screen_catalog --catalog test/media_catalog.dart
//
// The photo and the avatar are generated placeholders unless a fixture is
// given below; the map is a stand-in. The manifest says which is which.
import 'package:plot_journal/main.dart';
import 'package:screen_catalog/screen_catalog.dart';

final catalog = ScreenCatalog(
  app: () => const PlotJournalApp(),
  screens: const [
    Screen.route(
      'plot-map',
      '/map',
      sources: ['lib/screens/plot_map_screen.dart'],
    ),
  ],
);

void main() => runScreenCatalog(catalog);
