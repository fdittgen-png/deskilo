// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4847 -- what a level is called on screen. A level is its id, never its
// name: two levels may share a name ("First floor" at two sites), and each
// surface that lists levels -- Reserve's level menu and chips, the desk
// calendar's groups -- tells them apart the same way.
import 'level.dart';

/// Level id → the name shown for it, among [levels] (in their order): its
/// own name, or, when another level of [levels] has the same name, that name
/// with its place among them ("First floor (2)").
Map<String, String> levelLabels(Iterable<Level> levels) {
  final counts = <String, int>{};
  for (final level in levels) {
    counts.update(_key(level.name), (n) => n + 1, ifAbsent: () => 1);
  }
  final seen = <String, int>{};
  return {
    for (final level in levels)
      level.id: counts[_key(level.name)]! < 2
          ? level.name
          : '${level.name} (${seen.update(_key(level.name), (n) => n + 1, ifAbsent: () => 1)})',
  };
}

/// Two names a reader takes for the same one are the same name.
String _key(String name) => name.trim().toLowerCase();
