import 'package:flutter/widgets.dart';

/// A bed in the garden.
class Bed {
  const Bed({
    required this.id,
    required this.name,
    required this.crop,
    required this.emoji,
    required this.note,
    required this.daysToHarvest,
    required this.progress,
    this.needsWater = false,
  });

  final String id;
  final String name;
  final String crop;
  final String emoji;
  final String note;
  final int daysToHarvest;
  final double progress;
  final bool needsWater;
}

/// One line of the journal.
class Entry {
  const Entry(this.day, this.title, this.detail, this.emoji);

  final String day;
  final String title;
  final String detail;
  final String emoji;
}

/// Where the app gets its data. The real app would read a database; the
/// catalog swaps in other implementations to show each state.
abstract class GardenRepository {
  const GardenRepository();

  Future<List<Bed>> beds();
  List<Entry> journal();
  String get gardenName;
}

class SampleGarden extends GardenRepository {
  const SampleGarden();

  @override
  String get gardenName => 'Mill Lane, plot 14';

  @override
  Future<List<Bed>> beds() async => const [
        Bed(
          id: 'a',
          name: 'Bed A',
          crop: 'Tomatoes',
          emoji: '🍅',
          note: 'First truss set. Pinch out side shoots on Sunday.',
          daysToHarvest: 21,
          progress: 0.7,
          needsWater: true,
        ),
        Bed(
          id: 'b',
          name: 'Bed B',
          crop: 'Carrots',
          emoji: '🥕',
          note: 'Thinned to 5 cm. Fleece is holding.',
          daysToHarvest: 34,
          progress: 0.45,
        ),
        Bed(
          id: 'c',
          name: 'Bed C',
          crop: 'Runner beans',
          emoji: '🌱',
          note: 'Up the canes. Slugs took two.',
          daysToHarvest: 48,
          progress: 0.3,
        ),
        Bed(
          id: 'd',
          name: 'Cold frame',
          crop: 'Lettuce',
          emoji: '🥬',
          note: 'Cut and come again. Sow the next tray.',
          daysToHarvest: 3,
          progress: 0.95,
        ),
      ];

  @override
  List<Entry> journal() => const [
        Entry('Sat', 'Watered beds A and D', '18 litres from the butt', '💧'),
        Entry('Thu', 'Picked 1.2 kg of lettuce', 'Cold frame, outer leaves',
            '🧺'),
        Entry('Tue', 'Netted the carrots', 'Fly barrier, 60 cm', '🕸️'),
        Entry('Sun', 'Sowed runner beans', '12 seeds, two per cane', '🌱'),
      ];
}

class EmptyGarden extends GardenRepository {
  const EmptyGarden();

  @override
  String get gardenName => 'New plot';

  @override
  Future<List<Bed>> beds() async => const [];

  @override
  List<Entry> journal() => const [];
}

class LongTextGarden extends GardenRepository {
  const LongTextGarden();

  @override
  String get gardenName =>
      'St Bartholomew and Upper Thornfield Community Allotment Society, plot 114b';

  @override
  Future<List<Bed>> beds() async => const [
        Bed(
          id: 'a',
          name: 'Raised bed beside the north water trough',
          crop: 'Heritage beefsteak tomatoes (Brandywine, Black Krim)',
          emoji: '🍅',
          note: 'Blossom end rot on the lower fruit; water little and often '
              'and mulch before the dry week that is forecast.',
          daysToHarvest: 128,
          progress: 0.12,
          needsWater: true,
        ),
        Bed(
          id: 'b',
          name: 'Bed B',
          crop: 'Überraschungskürbis und Zuckermais',
          emoji: '🎃',
          note: 'Three sisters planting with the neighbours.',
          daysToHarvest: 1040,
          progress: 1,
        ),
      ];

  @override
  List<Entry> journal() => const [
        Entry(
          'Wed',
          'Rebuilt the compost bays with reclaimed pallets from the depot',
          'Four bays, turned the oldest heap twice, still far too wet',
          '♻️',
        ),
      ];
}

class OfflineGarden extends GardenRepository {
  const OfflineGarden();

  @override
  String get gardenName => 'Mill Lane, plot 14';

  @override
  Future<List<Bed>> beds() async =>
      throw const GardenUnavailable('The journal could not be opened.');

  @override
  List<Entry> journal() => const [];
}

class GardenUnavailable implements Exception {
  const GardenUnavailable(this.message);

  final String message;
}

/// Hands a [GardenRepository] down the tree. Wrap the app in one to replace
/// the data source, as a test or the screen catalog does.
class GardenScope extends InheritedWidget {
  const GardenScope(
      {super.key, required this.repository, required super.child});

  final GardenRepository repository;

  static GardenRepository of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GardenScope>()?.repository ??
      const SampleGarden();

  @override
  bool updateShouldNotify(GardenScope oldWidget) =>
      oldWidget.repository != repository;
}
