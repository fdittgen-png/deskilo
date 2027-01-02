// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A quote as its row in the list says it. It is no [CustomerQuote]: the revisions and their lines are read with the quote itself.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'customer_order_row.dart' show rowTotals;
import 'customer_quote.dart';
import 'order_next_step.dart';
import 'quote_net.dart';
import 'sales_list.dart' show SalesListRules, salesListPageOf;

/// What the list shows of a quote.
@immutable
class CustomerQuoteRow {
  const CustomerQuoteRow({
    required this.id,
    required this.subjectId,
    required this.status,
    this.customerName = '',
    this.reference,
    this.expired = false,
    this.wasSetAside = false,
    this.amendment,
    this.validUntil,
    this.totals,
    this.incomplete = false,
    this.netSoFar,
  });

  /// A row as the server answers it.
  factory CustomerQuoteRow.fromJson(JsonReader r) => CustomerQuoteRow(
    id: r.string('quote_id'),
    subjectId: r.string('subject_id'),
    customerName: r.stringOr('customer_name'),
    reference: r.stringOrNull('reference'),
    status: QuoteStatus.of(r.string('status')) ?? (throw FormatException('unknown quote status: ${r.string('status')}')),
    expired: r.isTrue('expired'),
    wasSetAside: r.isTrue('was_set_aside'),
    amendment: r.intOrNull('amendment'),
    validUntil: r.dateTimeOrNull('valid_until'),
    totals: rowTotals(r),
    incomplete: r.isTrue('incomplete'),
    netSoFar: switch (r.objectOrNull('net_so_far')) {
      final n? => (minor: n.integer('net_minor'), currency: n.string('currency')),
      null => null,
    },
  );

  /// The row of a whole [quote] of a business that counts in [currency], its customer called [customerName].
  factory CustomerQuoteRow.of(CustomerQuote quote, {String customerName = '', String? currency}) {
    final incomplete = quote.shown?.missing.isNotEmpty ?? false;
    final lines = quote.draft?.lines ?? const [];
    final nets = currency == null ? const <int?>[] : [for (final line in lines) quoteLineNetMinor(line, currency)];
    return CustomerQuoteRow(
      id: quote.id,
      subjectId: quote.subjectId,
      customerName: customerName,
      reference: quote.reference,
      status: quote.status,
      expired: quote.expired,
      wasSetAside: quote.setAside != null,
      amendment: quote.amendment?.revision,
      validUntil: quote.shown?.validUntil,
      totals: quote.saidTotals,
      incomplete: incomplete,
      netSoFar: quote.saidTotals != null || incomplete || currency == null || nets.isEmpty || nets.contains(null)
          ? null
          : (minor: nets.fold(0, (sum, n) => sum + n!), currency: currency),
    );
  }

  final String id;
  final String subjectId;

  /// The customer as the server names them.
  final String customerName;
  final String? reference;
  final QuoteStatus status;

  /// Sent, not accepted, and past its validity on the day of the business.
  final bool expired;
  final bool wasSetAside;

  /// The revision being written while the customer has another.
  final int? amendment;
  final DateTime? validUntil;

  /// Null while nobody knows what the quote comes to.
  final QuoteTotals? totals;

  /// A draft that misses something has no amount yet.
  final bool incomplete;

  /// What the lines of a complete draft come to before VAT, in the currency of the business.
  final ({int minor, String currency})? netSoFar;
}

/// Whether [quote] stands in [status] for the chips: an offer past its validity is among the sent ones no more.
bool _stands(CustomerQuote quote, QuoteStatus status) =>
    quote.status == status && !(quote.expired && status == QuoteStatus.sent);

/// How a page is made of whole quotes.
final _rules = SalesListRules<CustomerQuote>(
  id: (q) => q.id,
  subject: (q) => q.subjectId,
  reference: (q) => q.reference,
  total: (q) => switch (q.saidTotals) {
    final t? => (currency: t.currency, minor: t.totalCents),
    null => null,
  },
  counted: {
    for (final status in const [QuoteStatus.draft, QuoteStatus.sent, QuoteStatus.accepted])
      status.name: (q) => _stands(q, status),
  },
  keeps: (_, _) => true,
  sorts: {
    'state': (q) => q.status.index,
    'valid-until': (q) => q.shown?.validUntil.millisecondsSinceEpoch,
    'total': (q) => q.saidTotals?.totalCents,
  },
);

/// The page a quote list asks for, made of [all] its quotes: for the Demo and for a server that answers only whole quotes.
SalesListPage<CustomerQuoteRow> quotePageOf(
  List<CustomerQuote> all,
  SalesListQuery query, {
  Map<String, Object?>? after,
  int limit = salesListPageSize,
  SalesListKnown known = nothingKnown,
}) => salesListPageOf(
  all,
  query,
  rules: _rules,
  names: known.names,
  after: after,
  limit: limit,
).shownAs((q) => CustomerQuoteRow.of(q, customerName: known.names[q.subjectId] ?? '', currency: known.currency));
