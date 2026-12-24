// SPDX-License-Identifier: AGPL-3.0-or-later

/// How the host names its controls in what is recorded and in a guide: by
/// their string key when it is one of its own, by the pattern the key fits
/// ("row-{}"), else by one name for all the rest. So a value that is typed or
/// comes from a record never gets into a name.
class ControlNames {
  /// The names of a host: the keys that are names as they stand ([exact]), the
  /// [patterns] of the keys with something variable in them, each hole written
  /// "{}", what a control is called that has neither ([unnamed]), and how the
  /// keys of the recorder's own controls begin ([ownPrefixes]).
  ControlNames({
    required this.exact,
    required Iterable<String> patterns,
    required this.unnamed,
    this.ownPrefixes = const [],
  }) : _patterns = [for (final p in patterns) (p, p.split('{}'))];

  /// The keys that are names as they stand.
  final Set<String> exact;

  /// What a control is called whose key is not among the names.
  final String unnamed;

  /// How the keys of the controls that belong to the recorder and the guide
  /// begin: what is done with them is part of no task.
  final List<String> ownPrefixes;

  final List<(String, List<String>)> _patterns;

  /// Whether the control with [key] belongs to the recorder or the guide.
  bool isOwn(String? key) => key != null && ownPrefixes.any(key.startsWith);

  /// The name of the control with [key]: the key itself, the longest pattern
  /// it fits, or [unnamed].
  String nameOf(String? key) {
    if (key == null) return unnamed;
    if (exact.contains(key)) return key;
    String? best;
    for (final (pattern, parts) in _patterns) {
      if (!_fits(parts, key)) continue;
      if (best == null || pattern.length > best.length) best = pattern;
    }
    return best ?? unnamed;
  }

  /// Whether [key] is [parts] with something non-empty between each two: the
  /// first part a prefix, the last a suffix, the middle ones in order. Linear:
  /// no regular expression, nothing to backtrack.
  static bool _fits(List<String> parts, String key) {
    if (!key.startsWith(parts.first) || !key.endsWith(parts.last)) return false;
    final end = key.length - parts.last.length;
    var at = parts.first.length;
    for (var i = 1; i < parts.length - 1; i++) {
      // A hole needs at least one character: a key that ends first does not
      // fit (indexOf past the end throws).
      if (at + 1 > end) return false;
      final found = key.indexOf(parts[i], at + 1);
      if (found < 0 || found + parts[i].length > end) return false;
      at = found + parts[i].length;
    }
    return end > at;
  }
}
