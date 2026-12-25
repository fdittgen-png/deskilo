// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3702 -- the levels the setup screen holds as a candidate: what the owner
// chose by hand, else the recommendation for the processes the answers name,
// else the level the business has; then checked against the levels' needs.
import 'setup_levels.dart';

/// The candidate vector and the levels kept up because another level needs
/// them ([holdRecomputedAtNeeds]). Only the processes in [recompute] follow
/// the recommendation.
({
  SetupLevelVector vector,
  Map<SetupProcess, ({SetupProcess by, String level})> held,
})
setupCandidate({
  required SetupLevelVector current,
  required Map<SetupProcess, SetupRecommendation> recommended,
  required Map<SetupProcess, String> chosen,
  required Set<SetupProcess> recompute,
}) => holdRecomputedAtNeeds(
  {
    for (final p in SetupProcess.values)
      p: chosen[p] ?? (recompute.contains(p) ? recommended[p]!.level : current[p]!),
  },
  {
    for (final p in recompute)
      if (chosen[p] == null) p,
  },
);
