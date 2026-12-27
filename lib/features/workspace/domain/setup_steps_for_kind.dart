// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4223 — a business whose primary kind keeps places off (a practice, a
// salon) is not offered the steps that exist for places: the places
// themselves, the kiosk and badges, a first booking of a place. They are the
// steps whose feature is `placeBooking` or needs it. They come back when the
// business is of a kind that has places, or places are switched on; nothing is
// written and no stored choice is removed. Pure Dart.
import 'package:meta/meta.dart';

import 'known_business_kind.dart';
import 'setup_status.dart';
import 'setup_steps.dart';
import 'workspace_feature.dart';

/// The ids of the catalogue's steps that exist for places.
@visibleForTesting
final Set<String> setupStepsNeedingPlaces = {
  for (final step in setupSteps)
    if (_needsPlaces(step)) step.id,
};

/// The steps for places a business of the main kind [kind] is not offered
/// while its places are off: all of [setupStepsNeedingPlaces] but those its
/// kind has for a reason of its own ([SetupStep.alsoFor]).
Set<String> setupStepsHiddenWithoutPlaces(KnownBusinessKind? kind) => kind == null
    ? setupStepsNeedingPlaces
    : {
        for (final step in setupSteps)
          if (_needsPlaces(step) && step.alsoFor?.kind != kind) step.id,
      };

bool _needsPlaces(SetupStep step) {
  const places = WorkspaceFeature.placeBooking;
  if (step.alsoNeeds == places) return true;
  final feature = step.feature;
  return feature != null &&
      (feature == places ||
          feature == WorkspaceFeature.bookingPolicies ||
          // the terminal is no longer under places (it also serves sessions), but its setup step is the place
          // kiosk's: a business without places turns the terminal on from Features or with the setup assistant's
          // door tablet, which sessions make available
          feature == WorkspaceFeature.kioskMode ||
          requirementChain(feature).contains(places) ||
          requirementChain(feature).contains(WorkspaceFeature.kioskMode));
}

extension SetupStatusForKind on SetupStatus {
  /// This status without [ids] (the steps a business is not offered); the
  /// milestones are the server's own and stay as they are. The first goal
  /// keeps the steps that are left, and goes when none is, unless the owner
  /// chose it.
  SetupStatus withoutSteps(Set<String> ids) {
    final kept = [
      for (final s in steps)
        if (!ids.contains(s.step)) s,
    ];
    return SetupStatus(
      steps: kept,
      milestones: milestones,
      goalChoices: goalChoices,
      firstGoal: firstGoal?.withStepsOf(kept, kept: goalChoices.chosen),
    );
  }
}
