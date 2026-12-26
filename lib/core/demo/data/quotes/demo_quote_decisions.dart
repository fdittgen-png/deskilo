// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the customer's answer to a sent quote, and the order an accepted one becomes (#4623 SO2, SO3): what the
// order takes from it, and the quote converted once its order is invoiced.
import '../fake_customer_orders.dart' show DemoQuoteForOrder;
import 'demo_quote_book.dart';
import 'demo_quote_rules.dart';
import 'demo_quotes_domain.dart';

class DemoQuoteDecisions {
  DemoQuoteDecisions(this._b);

  final DemoQuoteBook _b;

  void record(String workspaceId, String quoteId, QuoteDecisionInput input) {
    final q = _b.find(workspaceId, quoteId);
    final current = q.current;
    if (q.status != QuoteStatus.sent ||
        current == null ||
        current.revision != input.revision) {
      throw const QuoteRefusal(QuoteRefusalKind.state);
    }
    if (demoDecisionRefusal(input, current, _b.now()) case final refusal?) {
      throw refusal;
    }
    q
      ..status = input.accepted ? QuoteStatus.accepted : QuoteStatus.declined
      ..decision = QuoteDecision(
        accepted: input.accepted,
        revision: input.revision,
        decidedOn: input.decidedOn,
        source: input.source,
        evidence: input.evidence,
      );
  }

  /// #4623 SO2 -- what an order takes from the accepted quote [quoteId]: null unless it is accepted and not invoiced.
  DemoQuoteForOrder? forOrder(String workspaceId, String quoteId) {
    final q = _b.of(workspaceId).byId(quoteId);
    final decision = q?.decision;
    if (q == null || q.status != QuoteStatus.accepted || decision == null) {
      return null;
    }
    final accepted = q.revisions.firstWhere(
      (r) => r.revision == decision.revision,
    );
    return (
      subjectId: q.subjectId,
      reference: q.reference,
      revision: accepted.revision,
      lines: accepted.lines,
      customerReference: accepted.purchaseOrder.isNotEmpty
          ? accepted.purchaseOrder
          : accepted.buyerReference,
      notes: accepted.notes,
      termsProfileId: accepted.termsProfileId,
      wantedOn: accepted.header.requestedOn,
    );
  }

  /// How the goods of the accepted quote [quoteId] change hands and where they go, as its accepted revision says.
  Map<String, Object?> handoverOf(String workspaceId, String quoteId) {
    final q = _b.of(workspaceId).byId(quoteId);
    final revision = q?.revisions.where((r) => r.revision == q.decision?.revision).firstOrNull;
    if (revision == null) return const {};
    return {...revision.header.handover.toWire(), DocumentCharge.declinedKey: ?revision.header.chargesDeclined};
  }

  /// #4623 SO3 -- the order of [quoteId] was invoiced: the quote is converted, its one initial invoice that one.
  void convertedByOrder(
    String workspaceId,
    String quoteId,
    ({String id, String? number}) invoice,
  ) {
    _b.find(workspaceId, quoteId)
      ..status = QuoteStatus.converted
      ..invoiceId = invoice.id
      ..invoiceNumber = invoice.number;
  }
}
