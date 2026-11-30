/// Real fonts inside `flutter test`.
///
/// The test engine has no system fonts and no font fallback: text in a family
/// that is not loaded draws as boxes. This file loads the app's own fonts from
/// its font manifest, the platform default fonts from the Flutter SDK cache or
/// the host, and a colour emoji font.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Family the host's emoji font is registered under.
const String kEmojiFamily = 'ScreenCatalogEmoji';

/// Family used for labels the tool draws itself.
const String kLabelFamily = 'ScreenCatalogLabel';

/// What was loaded, for the manifest.
class FontReport {
  /// Families read from the app's `FontManifest.json`.
  final List<String> app = [];

  /// Source of the Android default font (`Roboto`), or empty.
  String roboto = '';

  /// Source of the iOS system font aliases, or empty.
  String cupertino = '';

  /// Path of the emoji font, or empty when none was found.
  String emoji = '';

  /// Things that could not be loaded.
  final List<String> problems = [];

  /// JSON form.
  Map<String, Object?> toJson() => {
        'app_families': app,
        'roboto': roboto,
        'ios_system': cupertino,
        'emoji': emoji,
        if (problems.isNotEmpty) 'problems': problems,
      };
}

FontReport? _report;
final Set<String> _emojiAliases = <String>{};
Uint8List? _emojiBytes;

/// Loads every font once per test process. Call inside `tester.runAsync`.
Future<FontReport> ensureFontsLoaded() async {
  final existing = _report;
  if (existing != null) return existing;
  final report = FontReport();
  _report = report;
  await _loadManifestFonts(report);
  await _loadRoboto(report);
  await _loadCupertinoAliases(report);
  await _loadEmoji(report);
  return report;
}

Future<void> _load(String family, List<Uint8List> fonts) async {
  final loader = FontLoader(family);
  for (final bytes in fonts) {
    loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Future<void> _loadManifestFonts(FontReport report) async {
  try {
    final raw = await rootBundle.loadString('FontManifest.json');
    final families = jsonDecode(raw) as List<Object?>;
    for (final entry in families) {
      final map = entry! as Map<String, Object?>;
      final family = map['family']! as String;
      final loader = FontLoader(family);
      for (final font in map['fonts']! as List<Object?>) {
        final asset = (font! as Map<String, Object?>)['asset']! as String;
        loader.addFont(rootBundle.load(asset));
      }
      await loader.load();
      report.app.add(family);
    }
  } on Object catch (e) {
    report.problems.add('font manifest: ${'$e'.split('\n').first}');
  }
}

String get _flutterRoot => Platform.environment['FLUTTER_ROOT'] ?? '';

List<File> _robotoFiles() {
  final dir = Directory('$_flutterRoot/bin/cache/artifacts/material_fonts');
  if (_flutterRoot.isEmpty || !dir.existsSync()) return const [];
  final files = dir.listSync().whereType<File>().where((f) {
    final name = f.uri.pathSegments.last.toLowerCase();
    return name.startsWith('roboto-') && name.endsWith('.ttf');
  }).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return files;
}

Future<void> _loadRoboto(FontReport report) async {
  final files = _robotoFiles();
  if (files.isEmpty) {
    report.problems.add('Roboto not found in the Flutter SDK cache');
    return;
  }
  final bytes = [for (final f in files) f.readAsBytesSync()];
  if (!report.app.contains('Roboto')) await _load('Roboto', bytes);
  final regular =
      files.indexWhere((f) => f.path.endsWith('Roboto-Regular.ttf'));
  final medium = files.indexWhere((f) => f.path.endsWith('Roboto-Medium.ttf'));
  final bold = files.indexWhere((f) => f.path.endsWith('Roboto-Bold.ttf'));
  await _load(kLabelFamily, [
    for (final i in [regular, medium, bold])
      if (i >= 0) bytes[i],
  ]);
  report.roboto = files.first.parent.path;
}

/// Family names Flutter uses for the iOS and macOS system font.
const List<String> _cupertinoFamilies = [
  'CupertinoSystemText',
  'CupertinoSystemDisplay',
  '.SF UI Text',
  '.SF UI Display',
  '.SF Pro Text',
  '.SF Pro Display',
  '.AppleSystemUIFont',
];

Future<void> _loadCupertinoAliases(FontReport report) async {
  final override = Platform.environment['SCREEN_CATALOG_SYSTEM_FONT'];
  final candidates = <String>[
    if (override != null && override.isNotEmpty) override,
    '/System/Library/Fonts/SFNS.ttf',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    for (final family in _cupertinoFamilies) {
      await _load(family, [bytes]);
    }
    report.cupertino = path;
    return;
  }
  final roboto = _robotoFiles();
  if (roboto.isEmpty) {
    report.problems.add('no font for the iOS system families');
    return;
  }
  final bytes = [for (final f in roboto) f.readAsBytesSync()];
  for (final family in _cupertinoFamilies) {
    await _load(family, bytes);
  }
  report.cupertino = 'Roboto (substitute: the iOS system font is not on this '
      'host)';
}

Future<void> _loadEmoji(FontReport report) async {
  final override = Platform.environment['SCREEN_CATALOG_EMOJI_FONT'];
  final candidates = <String>[
    if (override != null && override.isNotEmpty) override,
    '/System/Library/Fonts/Apple Color Emoji.ttc',
    '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf',
    '/usr/share/fonts/noto/NotoColorEmoji.ttf',
    '/usr/share/fonts/google-noto-emoji/NotoColorEmoji.ttf',
    '/usr/share/fonts/google-noto-color-emoji-fonts/NotoColorEmoji.ttf',
    r'C:\Windows\Fonts\seguiemj.ttf',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    _emojiBytes = bytes;
    await _load(kEmojiFamily, [bytes]);
    _emojiAliases.add(kEmojiFamily);
    report.emoji = path;
    return;
  }
  report.problems.add(
    'no colour emoji font on this host (set SCREEN_CATALOG_EMOJI_FONT); '
    'emoji will draw as boxes',
  );
}

/// Whether [text] holds characters a text font usually lacks: emoji,
/// pictographs, dingbats and arrows.
bool needsEmojiFallback(String text) {
  for (final rune in text.runes) {
    if (rune >= 0x1F000 ||
        (rune >= 0x2190 && rune <= 0x2BFF) ||
        rune == 0x200D ||
        rune == 0xFE0F ||
        rune == 0x00A9 ||
        rune == 0x00AE ||
        rune == 0x203C ||
        rune == 0x2049 ||
        rune == 0x2122 ||
        rune == 0x2139 ||
        (rune >= 0x3030 && rune <= 0x303D) ||
        (rune >= 0x3297 && rune <= 0x3299)) {
      return true;
    }
  }
  return false;
}

String _packageOf(TextStyle? style) {
  final family = style?.fontFamily;
  if (family == null || !family.startsWith('packages/')) return '';
  final rest = family.substring('packages/'.length);
  final slash = rest.indexOf('/');
  return slash < 0 ? '' : rest.substring(0, slash);
}

void _collectPackages(InlineSpan span, Set<String> into) {
  final pkg = _packageOf(span.style);
  if (pkg.isNotEmpty) into.add(pkg);
  if (span is TextSpan) {
    for (final child in span.children ?? const <InlineSpan>[]) {
      _collectPackages(child, into);
    }
  }
}

InlineSpan _withFallback(InlineSpan span, {required bool root}) {
  if (span is! TextSpan) return span;
  final style = span.style;
  TextStyle? patched = style;
  if (root && style == null) {
    patched = const TextStyle(fontFamilyFallback: [kEmojiFamily]);
  } else if (style != null &&
      (root || style.fontFamily != null || style.fontFamilyFallback != null)) {
    // A style declared with `package:` prefixes every fallback name with the
    // package, so the emoji font is also registered under that prefix and the
    // bare name is appended here.
    final pkg = _packageOf(style);
    final current = style.fontFamilyFallback ?? const <String>[];
    final prefix = pkg.isEmpty ? '' : 'packages/$pkg/';
    final bare = [
      for (final f in current)
        prefix.isNotEmpty && f.startsWith(prefix)
            ? f.substring(prefix.length)
            : f,
    ];
    if (!bare.contains(kEmojiFamily)) {
      patched = style.copyWith(fontFamilyFallback: [...bare, kEmojiFamily]);
    }
  }
  return TextSpan(
    text: span.text,
    style: patched,
    children: span.children == null
        ? null
        : [for (final c in span.children!) _withFallback(c, root: false)],
    recognizer: span.recognizer,
    mouseCursor: span.mouseCursor,
    onEnter: span.onEnter,
    onExit: span.onExit,
    semanticsLabel: span.semanticsLabel,
    locale: span.locale,
    spellOut: span.spellOut,
  );
}

/// Adds the emoji font as the last fallback of every paragraph under [root]
/// that contains emoji or symbols. Returns how many paragraphs were changed.
///
/// The app is not modified: only render objects already laid out for this
/// frame are touched, after the last build. Call inside `tester.runAsync`,
/// then pump one frame.
Future<int> applyEmojiFallback(RenderObject root) async {
  final bytes = _emojiBytes;
  if (bytes == null) return 0;
  final targets = <RenderParagraph>[];
  final packages = <String>{};
  void visit(RenderObject node) {
    if (node is RenderParagraph) {
      final text = node.text;
      if (needsEmojiFallback(text.toPlainText(includePlaceholders: false))) {
        targets.add(node);
        _collectPackages(text, packages);
      }
    }
    node.visitChildren(visit);
  }

  visit(root);
  for (final pkg in packages) {
    final alias = 'packages/$pkg/$kEmojiFamily';
    if (_emojiAliases.add(alias)) await _load(alias, [bytes]);
  }
  for (final paragraph in targets) {
    paragraph.text = _withFallback(paragraph.text, root: true);
  }
  return targets.length;
}
