// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names of the screens of the creation.
import '../../../../../l10n/app_localizations.dart';
import 'onboarding_screens.dart';

/// The name of [screen] in the line of steps.
String onboardingScreenLabel(AppLocalizations l10n, OnboardingScreenId screen) => switch (screen) {
  OnboardingScreenId.name => l10n.onboardingStepName,
  OnboardingScreenId.where => l10n.onboardingStepWhere,
  OnboardingScreenId.kind => l10n.onboardingStepKind,
  OnboardingScreenId.work => l10n.onboardingStepWork,
  OnboardingScreenId.plan => l10n.onboardingStepPlan,
  OnboardingScreenId.confirm => l10n.onboardingStepConfirm,
};
