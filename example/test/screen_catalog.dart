// Screen catalog for the example app. Run from this directory:
//
//   dart run screen_catalog
//   dart run screen_catalog --state all --frame
//   dart run screen_catalog --store ios,play --locale en-US
import 'package:flutter_test/flutter_test.dart';
import 'package:plot_journal/data.dart';
import 'package:plot_journal/main.dart';
import 'package:screen_catalog/screen_catalog.dart';

final catalog = ScreenCatalog(
  app: () => const PlotJournalApp(),
  screens: [
    const Screen.route(
      'home',
      '/',
      sources: ['lib/screens/home_screen.dart'],
      captions: {
        '': 'See what is ready this week',
        'de': 'Was diese Woche reif ist'
      },
    ),
    Screen.route(
      'sort-sheet',
      '/',
      sources: const ['lib/screens/home_screen.dart'],
      act: (tester) async {
        await tester.tap(find.byTooltip('Sort beds'));
      },
    ),
    const Screen.route(
      'bed',
      '/bed',
      sources: ['lib/screens/bed_screen.dart'],
      captions: {
        '': 'A journal for every bed',
        'de': 'Ein Tagebuch für jedes Beet'
      },
    ),
    const Screen.route(
      'new-entry',
      '/entry/new',
      sources: ['lib/screens/new_entry_screen.dart'],
      captions: {'': 'Log it in ten seconds', 'de': 'In zehn Sekunden notiert'},
    ),
    const Screen.route('settings', '/settings',
        sources: ['lib/screens/settings_screen.dart']),
    const Screen.route('welcome', '/welcome',
        sources: ['lib/screens/welcome_screen.dart']),
  ],
  states: [
    ScreenState.base,
    ScreenState(
      'empty',
      wrap: (child) =>
          GardenScope(repository: const EmptyGarden(), child: child),
    ),
    ScreenState(
      'long',
      wrap: (child) =>
          GardenScope(repository: const LongTextGarden(), child: child),
    ),
    ScreenState(
      'offline',
      wrap: (child) =>
          GardenScope(repository: const OfflineGarden(), child: child),
    ),
  ],
);

void main() => runScreenCatalog(catalog);
