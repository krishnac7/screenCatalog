/// Dependency-free screen selector matching.
library;

/// Matches an id glob, a section/id glob, or an exact `tag:NAME`.
bool matchesSelector(String selector,
    {required String id, required String section, required List<String> tags}) {
  if (selector.startsWith('tag:')) return tags.contains(selector.substring(4));
  final slash = selector.indexOf('/');
  if (slash >= 0) {
    if (section != selector.substring(0, slash)) return false;
    selector = selector.substring(slash + 1);
  }
  final pattern = selector
      .split('')
      .map((c) => c == '*'
          ? '.*'
          : c == '?'
              ? '.'
              : RegExp.escape(c))
      .join();
  return RegExp('^$pattern\$').hasMatch(id);
}
