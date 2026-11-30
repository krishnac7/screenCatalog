/// Dependency-free adapters for map-shaped widgets and schematic pins.
library;

import 'dart:math' as math;
import 'package:flutter/widgets.dart';

/// Projects a coordinate into [rect] relative to a Web Mercator camera.
Offset projectMapMarker({
  required double latitude,
  required double longitude,
  required double targetLatitude,
  required double targetLongitude,
  required double zoom,
  required Rect rect,
}) {
  final world = 256 * math.pow(2, zoom);
  double mercator(double lat) {
    final sine = math.sin(lat.clamp(-85.05112878, 85.05112878) * math.pi / 180);
    return .5 - math.log((1 + sine) / (1 - sine)) / (4 * math.pi);
  }

  // Select the closest world copy across the antimeridian.
  final delta = (longitude - targetLongitude + 180) % 360 - 180;
  return rect.center +
      Offset(delta / 360 * world,
          (mercator(latitude) - mercator(targetLatitude)) * world);
}

/// Finds the nearest GoogleMap-shaped ancestor of each native view by id.
Map<int, Object> mapWidgetsForViews(RenderObject root) {
  final maps = <int, Object>{};
  void visit(RenderObject object) {
    final creator = object.debugCreator;
    if (creator is DebugCreator) {
      int? id;
      try {
        final dynamic view = object;
        id = view.controller.viewId as int;
      } on Object catch (_) {
        // Most render objects are not platform views.
      }
      if (id != null) {
        creator.element.visitAncestorElements((ancestor) {
          if (ancestor.widget.runtimeType.toString() == 'GoogleMap') {
            maps[id!] = ancestor.widget;
            return false;
          }
          return true;
        });
      }
    }
    object.visitChildren(visit);
  }

  visit(root);
  return maps;
}

/// Paints visible pins from a GoogleMap widget's public shape; no plugin import.
/// Returns null for an unsupported shape, otherwise the number of visible pins.
int? paintMapMarkers(Canvas canvas, Rect rect, Object? widget) {
  if (widget == null || widget.runtimeType.toString() != 'GoogleMap') {
    return null;
  }
  try {
    final dynamic map = widget;
    final dynamic camera = map.initialCameraPosition;
    final dynamic target = camera.target;
    final lat = (target.latitude as num).toDouble();
    final lon = (target.longitude as num).toDouble();
    final zoom = (camera.zoom as num).toDouble();
    if (!lat.isFinite || !lon.isFinite || !zoom.isFinite) return null;
    final positions = <Offset>[];
    for (final dynamic marker in map.markers as Iterable) {
      try {
        final dynamic position = marker.position;
        final point = projectMapMarker(
            latitude: (position.latitude as num).toDouble(),
            longitude: (position.longitude as num).toDouble(),
            targetLatitude: lat,
            targetLongitude: lon,
            zoom: zoom,
            rect: rect);
        if (point.dx.isFinite && point.dy.isFinite && rect.contains(point)) {
          positions.add(point);
        }
      } on Object catch (_) {
        // One malformed marker does not suppress other well-formed markers.
      }
    }
    final paint = Paint()..color = const Color(0xFFD32F2F);
    for (final point in positions) {
      canvas.drawPath(
          Path()
            ..moveTo(point.dx, point.dy)
            ..lineTo(point.dx - 6, point.dy - 10)
            ..lineTo(point.dx + 6, point.dy - 10)
            ..close(),
          paint);
      canvas.drawCircle(point - const Offset(0, 12), 7, paint);
      canvas.drawCircle(point - const Offset(0, 12), 2,
          Paint()..color = const Color(0xFFFFFFFF));
    }
    return positions.length;
  } on Object catch (_) {
    return null;
  }
}
