/// Store screenshot targets.
///
/// Pixel sizes were read from the two official pages on 2026-11-29:
/// Apple "Screenshot specifications" (App Store Connect help) and Google
/// "Add preview assets to showcase your app" (Play Console help). Stores
/// change these tables; check the pages before a submission.
/// Play preset mapping rechecked 2026-11-29 against
/// https://support.google.com/googleplay/android-developer/answer/9866151
/// (2160 x 3840 is this package's 10-inch preset, not a unique required size).
library;

/// One output size for a store listing.
class StoreTarget {
  /// Creates a target.
  const StoreTarget({
    required this.id,
    required this.store,
    required this.label,
    required this.width,
    required this.height,
    required this.device,
    required this.folder,
    required this.required,
  });

  /// Identifier used on the command line.
  final String id;

  /// `ios` or `play`.
  final String store;

  /// Name the store uses for this size class.
  final String label;

  /// Output width in pixels.
  final int width;

  /// Output height in pixels.
  final int height;

  /// Built-in device the screen is rendered on.
  final String device;

  /// Directory under the output root, with `{locale}` replaced. These are the
  /// layouts fastlane `deliver` and `supply` read.
  final String folder;

  /// Whether the store requires this class for a phone or tablet listing.
  final bool required;

  /// Every target this version knows.
  static const List<StoreTarget> all = [
    StoreTarget(
      id: 'ios-phone',
      store: 'ios',
      label: 'iPhone, Dynamic Island (medium), 1206 x 2622',
      width: 1206,
      height: 2622,
      device: 'phone',
      folder: 'fastlane/screenshots/{locale}',
      required: true,
    ),
    StoreTarget(
      id: 'ios-phone-large',
      store: 'ios',
      label: 'iPhone, Dynamic Island (large), 1320 x 2868',
      width: 1320,
      height: 2868,
      device: 'phone-large',
      folder: 'fastlane/screenshots/{locale}',
      required: false,
    ),
    StoreTarget(
      id: 'ios-tablet',
      store: 'ios',
      label: 'iPad 13-inch, 2064 x 2752',
      width: 2064,
      height: 2752,
      device: 'tablet',
      folder: 'fastlane/screenshots/{locale}',
      required: false,
    ),
    StoreTarget(
      id: 'play-phone',
      store: 'play',
      label: 'Phone, 1080 x 1920 (9:16)',
      width: 1080,
      height: 1920,
      device: 'android',
      folder: 'fastlane/metadata/android/{locale}/images/phoneScreenshots',
      required: true,
    ),
    StoreTarget(
      id: 'play-tablet-7',
      store: 'play',
      label: '7-inch tablet, 1440 x 2560 (9:16)',
      width: 1440,
      height: 2560,
      device: 'android-tablet',
      folder: 'fastlane/metadata/android/{locale}/images/sevenInchScreenshots',
      required: false,
    ),
    StoreTarget(
      id: 'play-tablet-10',
      store: 'play',
      label: '10-inch tablet, 2160 x 3840 (9:16)',
      width: 2160,
      height: 3840,
      device: 'android-tablet-10',
      folder: 'fastlane/metadata/android/{locale}/images/tenInchScreenshots',
      required: false,
    ),
  ];

  /// Expands `ios`, `play`, `all` or target ids into targets. `ios` and
  /// `play` select the required classes only. Unknown names throw.
  static List<StoreTarget> resolve(List<String> names) {
    final out = <StoreTarget>[];
    for (final name in names) {
      if (name == 'all') {
        out.addAll(all);
      } else if (name == 'ios' || name == 'play') {
        out.addAll(all.where((t) => t.store == name && t.required));
      } else {
        final hit = all.where((t) => t.id == name).toList();
        if (hit.isEmpty) {
          throw ArgumentError(
            'unknown store target "$name"; known: ios, play, all, '
            '${all.map((t) => t.id).join(', ')}',
          );
        }
        out.addAll(hit);
      }
    }
    final seen = <String>{};
    return [
      for (final t in out)
        if (seen.add(t.id)) t,
    ];
  }
}
