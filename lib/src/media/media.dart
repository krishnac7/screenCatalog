/// Media fixtures and honest substitutes for content without a test host.
library;

import 'dart:ui';
import 'package:flutter/foundation.dart';

/// What stands in for content a test cannot produce.
@immutable
class CatalogMedia {
  /// Creates media settings; the first matching rule wins.
  const CatalogMedia(
      {this.images = const [],
      this.placeholders = true,
      this.platformViews = const []});

  /// URL fixtures, in priority order.
  final List<ImageFixture> images;

  /// Generate pictures for unmatched image URLs.
  final bool placeholders;

  /// Platform view rules, before built-in rules.
  final List<PlatformViewStandIn> platformViews;
}

/// Answers every URL matching [pattern] with the bytes of [file].
@immutable
class ImageFixture {
  /// Creates a fixture relative to the app root.
  const ImageFixture(this.pattern, this.file);

  /// Whole-URL glob or regular expression.
  final Pattern pattern;

  /// Picture path relative to the test working directory.
  final String file;
}

/// What to paint where a platform view would be.
@immutable
class PlatformViewStandIn {
  /// Creates a platform view substitute.
  const PlatformViewStandIn(
      {this.viewType = '*',
      this.image,
      this.label,
      this.paint,
      this.map = false});

  /// Whole-type glob or regular expression.
  final Pattern viewType;

  /// Picture file painted with cover fitting.
  final String? image;

  /// Corner label; empty hides it.
  final String? label;

  /// Paint a generated map when no image is given.
  final bool map;

  /// Optional custom painter.
  final void Function(Canvas canvas, Rect rect, PlatformViewInfo info)? paint;
}

/// Context supplied to a custom platform view painter.
@immutable
class PlatformViewInfo {
  /// Creates painting context.
  const PlatformViewInfo(
      {required this.id,
      required this.viewType,
      required this.rect,
      required this.dark,
      this.mapWidget});

  /// Platform view or texture identifier.
  final int id;

  /// Recorded native view type.
  final String viewType;

  /// Bounds in the containing layer.
  final Rect rect;

  /// Whether this frame uses dark appearance.
  final bool dark;

  /// Nearest map-shaped ancestor, when known.
  final Object? mapWidget;
}

/// One resolved HTTP request.
@immutable
class MediaEvent {
  /// Records a URL, content kind and resolution method.
  const MediaEvent(this.url, this.kind, this.how);

  /// Requested URL.
  final String url;

  /// Content category.
  final String kind;

  /// Fixture, cache, fetch, placeholder or refusal.
  final String how;

  /// Manifest representation.
  Map<String, Object?> toJson() => {'url': url, 'kind': kind, 'how': how};
}

/// Matches a whole string glob or a regular expression search.
bool mediaMatches(Pattern pattern, String value) {
  if (pattern is RegExp) return pattern.hasMatch(value);
  final glob = pattern
      .toString()
      .split('')
      .map((c) => c == '*'
          ? '.*'
          : c == '?'
              ? '.'
              : RegExp.escape(c))
      .join();
  return RegExp('^$glob\$', dotAll: true).hasMatch(value);
}
