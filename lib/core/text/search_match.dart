// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one rule by which words find something: the search of the app and the filter over the settings values.

/// Whether every word of [query] is in one of [texts], whatever the case.
bool searchMatches(String query, Iterable<String?> texts) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))
    ..removeWhere((w) => w.isEmpty);
  if (words.isEmpty) return false;
  final hay = [
    for (final t in texts)
      if (t != null) t.toLowerCase(),
  ].join(' ');
  return words.every(hay.contains);
}
