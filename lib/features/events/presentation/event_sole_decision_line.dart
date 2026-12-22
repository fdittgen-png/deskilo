// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of a decision somebody took on what is their own as the only person who could: what, for how much, on which
// document.
import '../../../core/i18n/money_format.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/own_decision.dart';
import '../domain/workspace_event.dart';

/// The purchase document a `sole_decision` [event] is about, or null when it names none.
String? soleDecisionPurchaseOf(WorkspaceEvent event) => switch (event.payload['purchase_id']) {
  final String id when id.isNotEmpty => id,
  _ => null,
};

/// The line of a `sole_decision` [event] of [actor]; [currency] writes the amounts of the business.
String soleDecisionLine(AppLocalizations l10n, WorkspaceEvent event, String actor, MoneyFormat currency) {
  final cents = (event.payload['amount_cents'] as num?)?.toInt() ?? 0;
  final code = '${event.payload['currency'] ?? ''}';
  final reference = '${event.payload['reference'] ?? ''}';
  final line = l10n.eventSoleDecision(
    actor,
    l10n.soleDecisionWhat(SoleDecisionKind.nameOf('${event.payload['what'] ?? ''}')),
    // a document in another currency keeps its own
    (code.isEmpty || code == currency.code ? currency : moneyFormat(code, locale: l10n.localeName)).formatMinor(cents),
  );
  return reference.isEmpty ? line : '$line · $reference';
}
