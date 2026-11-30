/// Bounded expansion of the largest vertical viewport for full-page captures.
library;

import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

ScrollableState? _largest(WidgetTester tester) {
  final candidates = tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .where(
          (s) => axisDirectionToAxis(s.position.axisDirection) == Axis.vertical)
      .toList()
    ..sort((a, b) =>
        b.position.viewportDimension.compareTo(a.position.viewportDimension));
  return candidates.isEmpty ? null : candidates.first;
}

/// Expands the view at most six times and returns its final logical height.
Future<double> expandFullPage(WidgetTester tester, double maximum,
    Future<void> Function() settle, List<String> warnings) async {
  if (!maximum.isFinite || maximum <= 0) {
    throw ArgumentError.value(
        maximum, 'fullPageMax', 'must be finite and positive');
  }
  final ratio = tester.view.devicePixelRatio;
  final width = tester.view.physicalSize.width;
  maximum = math.min(maximum, 40000000 / (width * ratio));
  var height = math.min(tester.view.physicalSize.height / ratio, maximum);
  tester.view.physicalSize = Size(width, height * ratio);
  await settle();
  for (var i = 0; i < 6; i++) {
    final scrollable = _largest(tester);
    if (scrollable == null) break;
    final position = scrollable.position;
    if (position.pixels != position.minScrollExtent) {
      position.jumpTo(position.minScrollExtent);
      await settle();
    }
    final extent = position.maxScrollExtent;
    if (extent <= 0) break;
    if (height >= maximum) break;
    height = math.min(maximum, height + extent);
    tester.view.physicalSize = Size(width, height * ratio);
    await settle();
  }
  if ((_largest(tester)?.position.maxScrollExtent ?? 0) > 0) {
    warnings.add(height >= maximum
        ? 'full-page height capped at $maximum logical px; content remains scrollable'
        : 'full-page stopped after six expansions; content remains scrollable');
  }
  return height;
}
