// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../l10n/app_localizations.dart';
import '../../../l10n/dictionary_labels.dart';
import '../domain/setup_status.dart';

/// The first goal of a business as a person reads it, on the guide's page and on its banner.
String setupGoalTitle(AppLocalizations l10n, SetupGoal goal) => switch (goal) {
  SetupGoal.invoice => l10n.setupFirstGoalInvoice,
  SetupGoal.classBooking || SetupGoal.appointment || SetupGoal.placeBooking => l10n.setupFirstGoalBooking,
  SetupGoal.membershipFee => l10n.setupFirstGoalFee,
};

/// How far a business is from [goal], and its [next] step; without one, that all is ready for the goal itself.
String setupGoalProgressLine(AppLocalizations l10n, SetupFirstGoal goal, SetupStepStatus? next) => next == null
    ? l10n.setupGoalReady
    : l10n.setupGoalBannerNext(goal.done, goal.steps.length, l10n.setupStepTitle(next.step));

/// Where a step stands, for the check before going live: the guide's own line for a step that is done or waits for the
/// owner, and for what the owner cannot settle there, why.
String setupStepWord(AppLocalizations l10n, SetupStepStatus step, {required bool hasPlaces, String? value}) =>
    switch (step.state) {
      SetupStepState.ready ||
      SetupStepState.needsConfiguration => setupStepLine(l10n, step, hasPlaces: hasPlaces, value: value),
      SetupStepState.unknown => l10n.setupOverviewUnchecked,
      final state => l10n.setupStateName(state.name),
    };

/// The second line of a step in the setup guide, by what stands behind it: its [value] in words where it has one, else
/// that it is done or holds the usual values, or what the step is about. The one place these words are chosen.
String setupStepLine(AppLocalizations l10n, SetupStepStatus step, {required bool hasPlaces, String? value}) =>
    switch ((step.settled, step.value, value)) {
      (true, _, final value?) => toBeginningOfSentenceCase(value, l10n.localeName),
      (true, _, _) => l10n.setupGuideDone,
      (_, SetupStepValue.usual, final value?) => l10n.setupValueUsualWith(value),
      (_, SetupStepValue.usual, _) => l10n.setupValueUsual,
      _ => l10n.setupStepHintFor(step.step, hasPlaces: hasPlaces),
    };

/// What [step] waits for, in words; null when it waits for nothing.
String? setupStepWaitsLine(AppLocalizations l10n, SetupStepStatus step) => step.settled || step.blockedBy.isEmpty
    ? null
    : l10n.setupGuideWaitsFor(step.blockedBy.map(l10n.setupStepTitle).join(', '));

/// Where a step stands, as its mark: the guide's list and the steps beside
/// a step on the desk (#3629) draw the same one.
IconData setupStepIcon(SetupStepState state) => switch (state) {
  SetupStepState.ready => Icons.check_circle_outline,
  SetupStepState.needsConfiguration => Icons.radio_button_unchecked,
  SetupStepState.blocked => Icons.hourglass_empty,
  SetupStepState.needsOperator => Icons.dns_outlined,
  SetupStepState.notApplicable => Icons.remove_circle_outline,
  SetupStepState.deferred => Icons.schedule,
  SetupStepState.unknown => Icons.help_outline,
};
