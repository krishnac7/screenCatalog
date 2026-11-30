/// A compact overview grouped in catalog section order.
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'compose.dart';
import 'render.dart';

/// Writes an overview of the first planned dimensions of each screen.
Future<String> writeOverview(List<FrameResult> results, String out) async {
  final screens = <String, List<FrameResult>>{};
  for (final r in results) {
    if (r.file.isNotEmpty) {
      screens.putIfAbsent(r.spec.screen.id, () => []).add(r);
    }
  }
  final groups = <String, List<SheetCell>>{};
  for (final entries in screens.values) {
    final first = entries.first;
    final twins = entries
        .where((r) =>
            r.spec.state.id == first.spec.state.id &&
            r.spec.device.id == first.spec.device.id &&
            r.spec.locale == first.spec.locale &&
            r.spec.textScale == first.spec.textScale)
        .toList()
      ..sort((a, b) => (a.spec.dark ? 1 : 0).compareTo(b.spec.dark ? 1 : 0));
    final images = <ui.Image>[];
    for (final r in twins) {
      images.add(await decodeImage(
          File('$out/${r.framed.isEmpty ? r.file : r.framed}')
              .readAsBytesSync(),
          targetWidth: 220));
    }
    final width = images.fold<int>(0, (n, i) => n + i.width);
    final height = images.fold<int>(0, (n, i) => math.max(n, i.height));
    final pair = await paintImage(width, height, (canvas) {
      var x = 0.0;
      for (final image in images) {
        canvas.drawImage(image, ui.Offset(x, 0), ui.Paint());
        x += image.width;
      }
    });
    groups.putIfAbsent(first.spec.screen.section, () => []).add(SheetCell(
        png: await pngOf(pair),
        title: first.spec.screen.id,
        detail: twins.map((r) => r.spec.theme).join(' / '),
        error: twins.any((r) => r.status == 'error')));
    pair.dispose();
    for (final image in images) {
      image.dispose();
    }
  }
  if (groups.isEmpty) return '';
  final other = groups.remove('');
  if (other != null) groups[''] = other;
  final sections = <ui.Image>[];
  for (final group in groups.entries) {
    sections.add(await decodeImage(await contactSheet(group.value,
        heading: group.key.isEmpty
            ? (groups.length > 1 ? 'Other' : 'Screens')
            : group.key,
        footer: 'flutter test · not a device capture',
        thumbWidth: 440)));
  }
  final width = sections.fold<int>(0, (n, i) => math.max(n, i.width));
  final height = sections.fold<int>(0, (n, i) => n + i.height);
  final overview = await paintImage(width, height, (canvas) {
    canvas.drawColor(const ui.Color(0xFFF4F3EF), ui.BlendMode.src);
    var y = 0.0;
    for (final section in sections) {
      canvas.drawImage(section, ui.Offset(0, y), ui.Paint());
      y += section.height;
    }
  });
  File('$out/overview.png').writeAsBytesSync(await pngOf(overview));
  overview.dispose();
  for (final section in sections) {
    section.dispose();
  }
  return 'overview.png';
}
