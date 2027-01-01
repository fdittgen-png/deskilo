// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of a decision somebody took on what is their own as the only person who could, or on the test side: what, for
// how much, on which document or on which kind of request.
import '../../../core/i18n/money_format.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/dictionary_labels.dart';
import '../domain/event_payload_from_json.dart';
import '../domain/sole_decision_from_json.dart';
import '../domain/workspace_event.dart';
import 'event_labels.dart';

/// The line of a sole_decision [event] of [actor]; [currency] writes the amounts of the business.
String soleDecisionLine(AppLocalizations l10n, WorkspaceEvent event, String actor, MoneyFormat currency) {
  final decided = SoleDecisionNotice.fromJson(event.payload);
  final what = l10n.soleDecisionLabel(decided.kind);
  // a document in another currency keeps its own
  final amount = switch (decided.amountCents) {
    final cents? => currency.inCurrency(decided.currency).formatMinor(cents),
    null => null,
  };
  final line = switch ((amount, decided.testSide)) {
    (final amount?, true) => l10n.testSideEventSoleDecision(actor, what, amount),
    (final amount?, false) => l10n.eventSoleDecision(actor, what, amount),
    (null, true) => l10n.testSideEventSoleDecisionPlain(actor, what),
    (null, false) => l10n.eventSoleDecisionPlain(actor, what),
  };
  final about = switch (decided.requestType) {
    final type? => eventTypeLabel(l10n, type),
    null => decided.reference,
  };
  return about.isEmpty ? line : '$line · $about';
}

/// The line of a supplier's bill whose tax [actor] stated afterwards, else the plain line of the event's type.
String billTaxOrFallbackLine(AppLocalizations l10n, WorkspaceEvent event, String actor) =>
    event.type == EventType.purchaseTaxQualified
    ? l10n.eventPurchaseTaxQualified(actor, event.billReference)
    : event.type == EventType.purchaseHoldEnded
    ? l10n.eventPurchaseHoldEnded(event.creditReference, event.billReference)
    : eventFallbackLine(l10n, event);
