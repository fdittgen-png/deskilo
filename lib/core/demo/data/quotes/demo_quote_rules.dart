// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the quotes' pure rules, as the server keeps them: the wire shape `customer_quote_v1` answers (read back
// through the real reader, so the Demo cannot drift from it), what a send needs, and when a decision is refused.
import '../demo_document_dates.dart';
import '../demo_document_handover.dart' show demoLineAddressesJson;
import '../demo_line_prices.dart' show demoLinePricesJson;
import '../fake_customer_orders.dart' show DemoOrderOfQuote;
import 'demo_frozen_line.dart' show demoFrozenVatTotals;
import 'demo_quote_records.dart';
import 'demo_quotes_domain.dart';

String _day(DateTime d) => d.toIso8601String().substring(0, 10);

/// The day [at] falls on.
DateTime demoQuoteDay(DateTime at) => DateTime(at.year, at.month, at.day);

/// The quote [q] as `customer_quote_v1` answers it on [today], with its order [order] if one was made.
CustomerQuote demoQuoteView(
  DemoQuote q, {
  required DateTime today,
  required String currency,
  required DemoOrderOfQuote? order,
  Map<String, Object?>? deposit,
  Map<String, Object?>? Function(DemoQuoteRevision revision)? abroad,
}) {
  final current = q.current;
  final d = q.decision;
  return CustomerQuote.fromJson({
    'quote_id': q.id,
    'subject_id': q.subjectId,
    'reference': q.reference,
    'status': q.status.name,
    'deposit': deposit,
    'expired':
        q.status == QuoteStatus.sent &&
        (current == null || current.validUntil.isBefore(demoQuoteDay(today))),
    'revisions': [
      for (final r in q.revisions)
        {
          'revision': r.revision,
          'status': r.sent ? 'sent' : 'draft',
          'draft_version': r.version,
          'issued_on': _day(r.issuedOn),
          'valid_until': _day(r.validUntil),
          'buyer_reference': r.buyerReference,
          'purchase_order': r.purchaseOrder,
          'notes': r.notes,
          'lines': r.sent ? r.frozen : [for (final l in r.lines) l.toDatedWire()],
          'totals': r.sent
              ? {
                  'total_cents': r.totalCents,
                  'currency': currency,
                  'vat_totals': demoFrozenVatTotals(r.frozen),
                }
              : null,
          'content_digest': r.sent ? 'demo-${q.id}-${r.revision}' : '',
          'superseded': r.superseded,
          'payment_term_profile_id': r.termsProfileId,
          'header': r.header.toWire(),
          'goods_abroad': r.superseded ? null : abroad?.call(r),
          'missing': r.sent ? const <String>[] : demoLinesMissing(r.lines, variantsOpen: r.variantsOpen),
          'line_prices': demoLinePricesJson(r.lines),
          'line_addresses': demoLineAddressesJson(r.lines),
        },
    ],
    'decision': d == null
        ? null
        : {
            'decision': d.accepted ? 'accepted' : 'declined',
            'revision': d.revision,
            'decided_on': _day(d.decidedOn),
            'source': d.source,
            'evidence': d.evidence,
          },
    'order': switch (order) {
      final o? => {
        'order_id': o.id,
        'reference': o.reference,
        'status': o.status,
      },
      null => null,
    },
    'set_aside': switch (q.setAside) {
      final aside? => {'at': aside.at.toIso8601String(), 'reason': aside.reason},
      null => null,
    },
    'conversion': q.invoiceId == null ? null : {'invoice_id': q.invoiceId},
  });
}

/// [lines] as a save of a quote dated [from] stores them under its [header], or the server's refusal: the quote's day
/// wanted replaces its lines' days, and neither it nor a line's own may come before the quote's date.
List<StandaloneLine> demoQuoteLinesDated(List<StandaloneLine> lines, QuoteHeader header, DateTime from) {
  final wanted = header.requestedOn;
  final dated = demoLinesUnderDay(lines, wanted);
  final refused = [
    // the quote's day is checked first and named alone, as the server does
    if (wanted != null && wanted.isBefore(from)) QuoteHeader.requestedOnKey else ...demoLinesTooEarly(dated, from),
  ];
  if (refused.isNotEmpty) throw QuoteRefusal(QuoteRefusalKind.incomplete, missing: refused);
  return dated;
}

/// The parts [lines] of a draft lack, by the server's names; `lines` when there is none. [variantsOpen] are the identities
/// of the lines whose variant is still to be chosen.
List<String> demoLinesMissing(List<StandaloneLine> lines, {required Set<String> variantsOpen}) => [
  if (lines.isEmpty) 'lines',
  for (final (i, l) in lines.indexed) ...[
    if (l.description.isEmpty) 'line_${i + 1}_description',
    if (l.quantity.isEmpty) 'line_${i + 1}_quantity',
    if (l.unitPrice.isEmpty) 'line_${i + 1}_unit_price',
    if (l.supply == 'goods' && l.itemId == null) 'line_${i + 1}_item',
    if (l.variantId == null && variantsOpen.contains(l.lineId)) 'line_${i + 1}_variant',
    if (l.unitCode.isEmpty) 'line_${i + 1}_unit',
    if (!l.sellsIsKnown) 'line_${i + 1}_sells',
  ],
];

/// Why the decision [decision] on [current] is refused on [today], or null when it stands.
QuoteRefusal? demoDecisionRefusal(
  QuoteDecisionInput decision,
  DemoQuoteRevision current,
  DateTime today,
) {
  final day = demoQuoteDay(today);
  if (decision.decidedOn.isAfter(day) ||
      decision.decidedOn.isBefore(current.issuedOn)) {
    return const QuoteRefusal(
      QuoteRefusalKind.incomplete,
      missing: ['decided_on'],
    );
  }
  final late =
      decision.decidedOn.isAfter(current.validUntil) ||
      day.isAfter(current.validUntil);
  return decision.accepted && late
      ? const QuoteRefusal(QuoteRefusalKind.expired)
      : null;
}
