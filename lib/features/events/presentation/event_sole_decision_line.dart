// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of a decision somebody took on what is their own as the only person who could: what, for how much, on which
// document.
import '../../../core/i18n/money_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/sole_decision_from_json.dart';
import '../domain/workspace_event.dart';

/// The line of a sole_decision [event] of [actor]; [currency] writes the amounts of the business.
String soleDecisionLine(AppLocalizations l10n, WorkspaceEvent event, String actor, MoneyFormat currency) {
  final decided = SoleDecisionNotice.fromJson(event.payload);
  final line = l10n.eventSoleDecision(
    actor,
    l10n.soleDecisionWhat(decided.kind),
    // a document in another currency keeps its own
    currency.inCurrency(decided.currency).formatMinor(decided.amountCents),
  );
  return decided.reference.isEmpty ? line : '$line · ${decided.reference}';
}
