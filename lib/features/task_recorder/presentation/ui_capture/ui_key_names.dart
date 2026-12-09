// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2142 — how the generic capture names a control: by its string key when the generated vocabulary lists it, by
// the longest pattern it fits ("perm-{}-{}"), else as a gap -- never by a value typed into it. And which keys are
// the recorder's own controls, never noted. #4746 -- apart from the capture's state. No widget.
import '../../domain/registry_ui.dart' show uiUnkeyed;
import '../../domain/ui_vocabulary.g.dart' show uiKeyPatterns, uiKeys;

final List<(String, List<String>)> _patterns = [
  for (final p in uiKeyPatterns) (p, p.split('{}')),
];

/// A key as the recorder may name it: listed, its pattern, or a gap.
String nameOfUiKey(String? key) {
  if (key == null) return uiUnkeyed;
  if (uiKeys.contains(key)) return key;
  String? best;
  for (final (pattern, parts) in _patterns) {
    if (!_fits(parts, key)) continue;
    if (best == null || pattern.length > best.length) best = pattern;
  }
  return best ?? uiUnkeyed;
}

/// Whether [key] is [parts] with something non-empty between each two: the first part a prefix, the last a
/// suffix, the middle ones in order. Linear: no regular expression, nothing to backtrack.
bool _fits(List<String> parts, String key) {
  if (!key.startsWith(parts.first) || !key.endsWith(parts.last)) return false;
  final end = key.length - parts.last.length;
  var at = parts.first.length;
  for (var i = 1; i < parts.length - 1; i++) {
    // A hole needs at least one character: a key that ends first does not fit (indexOf past the end throws).
    if (at + 1 > end) return false;
    final found = key.indexOf(parts[i], at + 1);
    if (found < 0 || found + parts[i].length > end) return false;
    at = found + parts[i].length;
  }
  return end > at;
}

/// The recorder's own controls (its indicator, its workbench, a guide's card): never noted.
bool isRecorderControlKey(String? key) =>
    key != null &&
    (key.startsWith('recording-indicator') ||
        key.startsWith('task-recorder') ||
        key.startsWith('task-recording') ||
        key.startsWith('task-workbench') ||
        key.startsWith('guide-'));
