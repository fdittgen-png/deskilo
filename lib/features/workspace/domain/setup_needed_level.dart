// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An addition can lack a whole level of a process: the level is then what the owner has to choose, not a dozen features
// one by one. This says which level that is.
import 'setup_levels.dart';
import 'workspace_feature.dart';

/// A level of a process that brings every feature somebody lacks.
typedef NeededLevel = ({SetupProcess process, String level});

/// The one level that brings all of [missing]: the lowest level of a process that holds them together with the levels
/// below it. Null when they come from more than one process, or when one of them belongs to no level.
NeededLevel? levelThatBrings(Iterable<WorkspaceFeature> missing) {
  if (missing.isEmpty) return null;
  for (final MapEntry(key: process, value: levels) in setupLevels.entries) {
    final open = missing.toSet();
    for (final level in levels) {
      open.removeAll(level.features);
      if (open.isEmpty) return (process: process, level: level.id);
    }
  }
  return null;
}
