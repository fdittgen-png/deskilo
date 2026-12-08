// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3), #3702 -- what a choice of levels means, read over a level table: a level's rank, the features a
// choice turns on and off, what a choice lacks against the levels' needs, and the #3702 hold of a recomputed level at
// what a kept level needs. One walk over the needs a choice has reached serves both of the last two. Pure Dart: the
// table is given, so a test can pass a small one.
import 'setup_level.dart';
import 'setup_process.dart';
import 'workspace_feature.dart';

/// A need of a level a choice has reached: [process]'s [level] needs [needed] at [minimum] or above.
typedef _NeedReached = ({
  SetupProcess process,
  SetupLevel level,
  SetupProcess needed,
  String minimum,
});

/// The rules of a level table.
class SetupLevelRules {
  const SetupLevelRules(this.levels);

  /// Every process's levels, lowest first.
  final Map<SetupProcess, List<SetupLevel>> levels;

  /// The rank of [level] within [process]; -1 when it is not one of its levels.
  int rank(SetupProcess process, String level) =>
      levels[process]!.indexWhere((l) => l.id == level);

  /// The features [vector] turns on and off: on up to each chosen level, off
  /// above it. A process the vector does not name is left as it is.
  ({Set<WorkspaceFeature> on, Set<WorkspaceFeature> off}) featureDelta(
    SetupLevelVector vector,
  ) {
    final on = <WorkspaceFeature>{};
    final off = <WorkspaceFeature>{};
    for (final MapEntry(key: process, value: chosen) in vector.entries) {
      final reached = rank(process, chosen);
      for (final (i, level) in levels[process]!.indexed) {
        (i <= reached ? on : off).addAll(level.features);
      }
    }
    return (on: on, off: off);
  }

  /// Every need of the levels [vector] has reached, for the processes it names but [except]. A level carries the needs
  /// of the levels below it: their features are on too.
  Iterable<_NeedReached> _needsReached(
    SetupLevelVector vector, {
    Set<SetupProcess> except = const {},
  }) sync* {
    for (final MapEntry(key: process, value: chosen) in vector.entries) {
      if (except.contains(process)) continue;
      for (final level in levels[process]!.take(rank(process, chosen) + 1)) {
        for (final MapEntry(key: needed, value: minimum)
            in level.needs.entries) {
          yield (
            process: process,
            level: level,
            needed: needed,
            minimum: minimum,
          );
        }
      }
    }
  }

  /// Whether [vector] holds [process] below [minimum].
  bool _below(SetupLevelVector vector, SetupProcess process, String minimum) =>
      rank(process, vector[process] ?? '') < rank(process, minimum);

  /// What [vector] lacks: each level whose [SetupLevel.needs] the vector
  /// does not meet, as `process.level → process.minimum`.
  List<String> gaps(SetupLevelVector vector) => [
    for (final n in _needsReached(vector))
      if (_below(vector, n.needed, n.minimum))
        '${n.process.name}.${n.level.id} → ${n.needed.name}.${n.minimum}',
  ];

  /// #3702 — [candidate] (the levels the screen holds, with the [recomputed]
  /// processes at their recommended level) checked against the levels' needs: a
  /// recomputed level is never set below what a KEPT level needs (money is not
  /// lowered under `invoices` while tax stays at `vat`). Returns the vector and,
  /// for each process raised, the kept level (`by`, `level`) that holds it there.
  ({
    SetupLevelVector vector,
    Map<SetupProcess, ({SetupProcess by, String level})> held,
  })
  holdRecomputedAtNeeds(
    SetupLevelVector candidate,
    Set<SetupProcess> recomputed,
  ) {
    final vector = {...candidate};
    final held = <SetupProcess, ({SetupProcess by, String level})>{};
    for (final n in _needsReached(candidate, except: recomputed)) {
      if (!recomputed.contains(n.needed) ||
          !_below(vector, n.needed, n.minimum)) {
        continue;
      }
      vector[n.needed] = n.minimum;
      held[n.needed] = (by: n.process, level: n.level.id);
    }
    return (vector: vector, held: held);
  }
}
