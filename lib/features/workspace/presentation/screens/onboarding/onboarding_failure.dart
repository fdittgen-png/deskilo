// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of the creation says after a failed press.
import '../../../../../l10n/app_localizations.dart';
import '../../../application/creation_intent.dart';
import '../../../domain/business_start.dart';

/// What the page says, and what that means for the entries and the way on.
typedef OnboardingFailure = ({String text, CreationFailure means});

/// The sentence for [error], and what it means. The server refusing a withdrawn currency, a business it has no room for or a
/// kind that changed since it was read says so in a sentence of its own. [earlier]: an earlier answer to the same request
/// never came.
OnboardingFailure onboardingFailureOf(AppLocalizations l10n, Object? error, {required bool earlier}) {
  final means = error == null ? CreationFailure.open : creationFailureOf(error, earlier: earlier);
  final text = switch (error) {
    final e? when isCurrencyWithdrawnRefusal(e) => l10n.refusalCurrencyWithdrawn,
    final e? when isServerFullRefusal(e) => l10n.refusalServerTakesNoBusiness,
    BusinessStartProfileChanged() => l10n.onboardingKindsChanged,
    _ => onboardingFailureKept(l10n, means)?.text ?? l10n.onboardingUnconfirmed,
  };
  return (text: text, means: means);
}

/// What the page says of a creation kept with what its answer said; null while it is open.
OnboardingFailure? onboardingFailureKept(AppLocalizations l10n, CreationFailure means) =>
    means == CreationFailure.open ? null : (text: l10n.onboardingNothingMade, means: means);
