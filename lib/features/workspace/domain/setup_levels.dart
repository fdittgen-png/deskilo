// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) — completeness as a level per process. Each process
// has ordered levels; a level lists the features it adds to the ones below
// it. Choosing level k of a process turns on its features up to k and off
// above it, so lowering a level is the same table read the other way. The
// presets are level vectors; the recommendation reads plain answers about
// the space and says why. Declarative and pure Dart: the app and the MCP
// read the same table.
//
// The one door to the setup levels, by the names the app has always used. Each part lives in its own small file: the
// processes (setup_process.dart), a level and a choice of levels (setup_level.dart), each process's levels as data
// (levels/), the quick starts (setup_presets.dart), and the rules that read a level table (setup_level_rules.dart).

import 'package:meta/meta.dart';

import 'levels/setup_level_table.dart';
import 'setup_level.dart';
import 'setup_level_rules.dart';
import 'setup_process.dart';
import 'workspace_feature.dart';

export 'levels/setup_level_table.dart' show setupLevels;
export 'setup_addition.dart';
export 'setup_level.dart';
export 'setup_presets.dart';
export 'setup_process.dart';
// The plain questions and the rules that turn them into levels.
export 'setup_question.dart';
export 'setup_recommendation.dart';

/// The rules of the app's own level table (`SetupLevelRules(setupLevels)`; tests read a level's rank there).
const _rules = SetupLevelRules(setupLevels);

/// The features [vector] turns on and off: on up to each chosen level, off
/// above it. A process the vector does not name is left as it is.
({Set<WorkspaceFeature> on, Set<WorkspaceFeature> off}) setupFeatureDelta(
  SetupLevelVector vector,
) => _rules.featureDelta(vector);

/// What [vector] lacks: each level whose [SetupLevel.needs] the vector
/// does not meet, as `process.level → process.minimum`.
@visibleForTesting
List<String> setupVectorGaps(SetupLevelVector vector) => _rules.gaps(vector);

/// What choosing [vector] over [current] would lack anew. A business whose stored features already leave a gap is not
/// kept from every other choice by it: the change neither makes it nor widens it.
List<String> setupChangeGaps({required SetupLevelVector current, required SetupLevelVector vector}) {
  final before = setupVectorGaps(current).toSet();
  return [
    for (final gap in setupVectorGaps(vector))
      if (!before.contains(gap)) gap,
  ];
}

/// #3702 — [candidate] with the [recomputed] processes never below what a kept level needs; see
/// [SetupLevelRules.holdRecomputedAtNeeds].
({
  SetupLevelVector vector,
  Map<SetupProcess, ({SetupProcess by, String level})> held,
})
holdRecomputedAtNeeds(
  SetupLevelVector candidate,
  Set<SetupProcess> recomputed,
) => _rules.holdRecomputedAtNeeds(candidate, recomputed);
