// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names of the screens of the creation.
import '../../../../../l10n/app_localizations.dart';
import 'onboarding_screens.dart';

/// The name of [screen] in the line of steps; the start is a plan only for a business with [places].
String onboardingScreenLabel(AppLocalizations l10n, OnboardingScreenId screen, {bool places = true}) => switch (screen) {
  OnboardingScreenId.name => l10n.onboardingStepName,
  OnboardingScreenId.where => l10n.onboardingStepWhere,
  OnboardingScreenId.kind => l10n.onboardingStepKind,
  OnboardingScreenId.work => l10n.onboardingStepWork,
  OnboardingScreenId.plan => places ? l10n.onboardingStepPlan : l10n.onboardingStepStart,
  OnboardingScreenId.confirm => l10n.onboardingStepConfirm,
};
