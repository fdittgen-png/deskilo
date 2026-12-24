// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payload of a sole_decision event, read once: what somebody decided on their own, as the only person who could or on the test side.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/sole_decision_kind.dart';
import 'workspace_event.dart';

/// One decision taken alone, as the activity log tells it.
final class SoleDecisionNotice {
  const SoleDecisionNotice({
    required this.kind,
    required this.amountCents,
    required this.currency,
    required this.purchaseId,
    required this.reference,
    this.requestType,
    this.testSide = false,
  });

  factory SoleDecisionNotice.fromJson(Map<String, Object?> payload) {
    final row = JsonReader(payload, context: 'sole_decision');
    return SoleDecisionNotice(
      kind: SoleDecisionKind.nameOf(row.stringOr('what')),
      amountCents: row.intOrNull('amount_cents'),
      currency: row.stringOr('currency'),
      purchaseId: row.stringOr('purchase_id'),
      reference: row.stringOr('reference'),
      requestType: switch (row.stringOr('event_type')) {
        '' => null,
        final type => EventType.fromDb(type),
      },
      testSide: row.boolOr('test_side', fallback: false),
    );
  }

  /// The name the wording chooses by.
  final String kind;

  /// The amount; null when the event says none, as for a request not everybody who reads the log may read.
  final int? amountCents;

  /// The currency of the document; empty when the event names none.
  final String currency;

  /// The document it was about; empty when the event names none.
  final String purchaseId;

  /// The supplier's number of the document; empty when it has none.
  final String reference;

  /// The kind of request it was about; null when it was about a document.
  final EventType? requestType;

  /// Whether it was decided on the test side.
  final bool testSide;
}
