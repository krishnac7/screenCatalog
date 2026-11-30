/// Gallery inspect helpers and evidence summaries. Pure Dart.
library;

import 'dart:convert';
import 'dart:io';

/// How a frame relates to its approved baseline, if any.
enum BaselineInspectStatus {
  /// No baseline comparison was configured for this run.
  none,

  /// Baseline mode is on but this frame has no approved picture.
  missing,

  /// Baseline exists and pixels match within [threshold].
  identical,

  /// Baseline exists and pixels differ beyond [threshold].
  changed,
}

/// Key for frames that share screen, state, theme, locale and text scale.
String inspectVariantKey(Map<String, Object?> frame) => [
      frame['screen'],
      frame['state'],
      frame['theme'],
      frame['locale'] ?? '',
      frame['text_scale'] ?? 1.0,
    ].join('|');

/// Parses a manifest `pixels` value such as `1206x2622`.
(int width, int height)? parseFramebufferSize(String? pixels) {
  if (pixels == null || pixels.isEmpty) return null;
  final match = RegExp(r'^(\d+)x(\d+)$').firstMatch(pixels.trim());
  if (match == null) return null;
  return (int.parse(match.group(1)!), int.parse(match.group(2)!));
}

/// Classifies one manifest frame entry.
BaselineInspectStatus baselineInspectStatus(
  Map<String, Object?> frame, {
  required double threshold,
  required bool baselineEnabled,
}) {
  if (!baselineEnabled) return BaselineInspectStatus.none;
  final diff = (frame['diff'] as Map?)?.cast<String, Object?>();
  if (diff == null) return BaselineInspectStatus.none;
  if (diff['baseline_missing'] == true) {
    return BaselineInspectStatus.missing;
  }
  if (diff['dimension_mismatch'] == true) {
    return BaselineInspectStatus.changed;
  }
  final ratio = (diff['ratio'] as num?)?.toDouble() ?? 0;
  if (ratio > threshold) return BaselineInspectStatus.changed;
  return BaselineInspectStatus.identical;
}

/// Sanitized per-frame records for the offline gallery inspect viewer.
List<Map<String, Object?>> inspectRecords(Map<String, Object?> manifest) {
  final frames =
      (manifest['frames'] as List? ?? const []).cast<Map<String, Object?>>();
  final config = (manifest['config'] as Map?)?.cast<String, Object?>() ?? {};
  final threshold = (config['threshold'] as num?)?.toDouble() ?? 0;
  final baselineEnabled = (manifest['inspect'] as Map?)?['baseline'] == true ||
      (config['baseline'] != null && '${config['baseline']}'.isNotEmpty);
  final records = [
    for (final f in frames)
      _record(f, threshold: threshold, baselineEnabled: baselineEnabled),
  ];
  _linkDeviceVariants(records);
  return records;
}

void _linkDeviceVariants(List<Map<String, Object?>> records) {
  final byVariant = <String, List<Map<String, Object?>>>{};
  for (final record in records) {
    final key = inspectVariantKey(record);
    record['variant_key'] = key;
    byVariant.putIfAbsent(key, () => []).add(record);
  }
  for (final group in byVariant.values) {
    group.sort((a, b) => '${a['device']}'.compareTo('${b['device']}'));
    final devices = [
      for (final r in group)
        {
          'id': r['id'],
          'device': r['device'],
          'current': r['current'],
          'pixels': r['pixels'],
          'logical_viewport': r['logical_viewport'],
          'pixel_ratio': r['pixel_ratio'],
        },
    ];
    for (final r in group) {
      r['devices'] = devices;
    }
  }
}

Map<String, Object?> _record(
  Map<String, Object?> f, {
  required double threshold,
  required bool baselineEnabled,
}) {
  final diff = (f['diff'] as Map?)?.cast<String, Object?>();
  final status = baselineInspectStatus(
    f,
    threshold: threshold,
    baselineEnabled: baselineEnabled,
  );
  final framebuffer = parseFramebufferSize(f['pixels'] as String?);
  return {
    'id': f['id'],
    'screen': f['screen'],
    'state': f['state'],
    'theme': f['theme'],
    'device': f['device'],
    'locale': f['locale'] ?? '',
    'text_scale': f['text_scale'] ?? 1.0,
    'status': f['status'],
    'current': _rel(f['framed'] ?? f['file']),
    'baseline': _rel(f['baseline_file']),
    'diff': _rel(diff?['file']),
    'baseline_status': status.name,
    if (diff?['ratio'] != null) 'diff_ratio': diff!['ratio'],
    if (diff?['changed_pixels'] != null)
      'changed_pixels': diff!['changed_pixels'],
    if (diff?['bbox'] != null) 'diff_bbox': diff!['bbox'],
    if (diff?['dimension_mismatch'] == true) 'dimension_mismatch': true,
    'has_errors': f['status'] == 'error',
    'errors': f['errors'] ?? const [],
    'warnings': f['warnings'] ?? const [],
    'media_count': (f['media'] as List? ?? const []).length,
    'steps_count': (f['steps'] as List? ?? const []).length,
    'pixels': f['pixels'],
    if (framebuffer != null) 'framebuffer_w': framebuffer.$1,
    if (framebuffer != null) 'framebuffer_h': framebuffer.$2,
    if (f['logical_viewport'] != null)
      'logical_viewport': f['logical_viewport'],
    if (f['pixel_ratio'] != null) 'pixel_ratio': f['pixel_ratio'],
  };
}

String? _rel(Object? path) {
  if (path == null) return null;
  final s = '$path';
  if (s.isEmpty || s == 'null') return null;
  if (s.contains('://') ||
      s.startsWith('/') ||
      s.startsWith(r'\') ||
      RegExp(r'^[A-Za-z]:[/\\]').hasMatch(s) ||
      s.contains('..')) {
    return null;
  }
  return s;
}

/// JSON string embedded in the gallery for the inspect script.
String inspectRecordsJson(Map<String, Object?> manifest) =>
    jsonEncode(inspectRecords(manifest));

/// Copies approved baseline frames into [outRoot] for offline viewing.
///
/// Does not modify files under [baselineRoot]. Returns an updated manifest with
/// relative `baseline_file` paths and an `inspect` summary.
Map<String, Object?> attachBaselineSnapshots({
  required Map<String, Object?> manifest,
  required String baselineRoot,
  required String outRoot,
}) {
  final config = (manifest['config'] as Map?)?.cast<String, Object?>() ?? {};
  final baseline = config['baseline'];
  if (baseline == null || '$baseline'.isEmpty) {
    return {
      ...manifest,
      'inspect': {
        'baseline': false,
        'backend': 'absent',
        'interaction': 'gallery_only',
      },
    };
  }
  final threshold = (config['threshold'] as num?)?.toDouble() ?? 0;
  final baseDir = Directory(baselineRoot);
  final frames = (manifest['frames'] as List).cast<Map<String, Object?>>();
  var copied = 0;
  var missing = 0;
  var identical = 0;
  var changed = 0;
  final updated = <Map<String, Object?>>[];
  for (final f in frames) {
    final id = '${f['id']}';
    final next = Map<String, Object?>.from(f);
    final src = File('${baseDir.path}/$id.png');
    if (src.existsSync()) {
      final rel = 'baseline/$id.png';
      File('$outRoot/$rel')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(src.readAsBytesSync());
      next['baseline_file'] = rel;
      copied++;
    }
    final st = baselineInspectStatus(
      next,
      threshold: threshold,
      baselineEnabled: true,
    );
    switch (st) {
      case BaselineInspectStatus.identical:
        identical++;
      case BaselineInspectStatus.changed:
        changed++;
      case BaselineInspectStatus.missing:
        missing++;
      case BaselineInspectStatus.none:
        break;
    }
    updated.add(next);
  }
  return {
    ...manifest,
    'frames': updated,
    'inspect': {
      'baseline': true,
      'threshold': threshold,
      'baseline_frames_copied': copied,
      'identical': identical,
      'changed': changed,
      'missing_baseline': missing,
      'fixture_render': 'flutter_tester_png',
      'interaction': 'static_frame',
      'backend': 'absent',
    },
  };
}

/// Returns a human-readable leak, or null when [html] looks safe for publishing.
String? galleryPrivacyLeak(String html) {
  for (final pattern in [
    RegExp(r'https?://'),
    RegExp(r'''file://'''),
    RegExp(r'''/Users/'''),
    RegExp(r'''/home/'''),
    RegExp(r'''\.private/'''),
  ]) {
    final m = pattern.firstMatch(html);
    if (m != null) return 'found ${pattern.pattern} at ${m.start}';
  }
  return null;
}
