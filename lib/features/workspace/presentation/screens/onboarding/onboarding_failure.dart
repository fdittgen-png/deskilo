// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of the creation says after a failed press.
import '../../../../../l10n/app_localizations.dart';
import '../../../application/creation_intent.dart';
import '../../../domain/business_start.dart';

/// The sentence for [error], and what it means. The server refusing the template, a withdrawn currency or a kind that changed
/// since it was read rolls everything back: nothing was made, and every entry stays. Any other failure may have created the
/// workspace.
({String text, bool template, bool nothingMade}) onboardingFailureOf(
  AppLocalizations l10n,
  Object? error,
) {
  final template = error != null && isTemplateRefusal(error);
  final withdrawn = error != null && isCurrencyWithdrawnRefusal(error);
  final kindsChanged = error is BusinessStartProfileChanged;
  final text = switch ((withdrawn, kindsChanged)) {
    (true, _) => l10n.refusalCurrencyWithdrawn,
    (_, true) => l10n.onboardingKindsChanged,
    _ => l10n.onboardingUnconfirmed,
  };
  return (text: text, template: template, nothingMade: template || withdrawn || kindsChanged);
}
