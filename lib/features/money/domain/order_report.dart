// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 — what an order confirmation prints: the customer in the address
// window, the order's reference, the day it was taken and the day it is wanted
// by, the day it ships when the seller promised one, the customer's own reference and the quote it came from, the
// discount on the whole order, how its goods change hands and where they go, its lines, each with the customer's own
// code for its article, and what they come to as the issuer froze them at the confirmation, each with its own
// days, the VAT per rate, the notes. Pure: the words and the formats come in; the amounts are the
// confirmed revision's own, never worked out again here. The lines and the VAT
// print as a quote's do.
library;


import 'customer_order.dart';
import 'invoice_due_terms.dart' show termsWithMethod;
import 'quote_report.dart';
import 'report_data_marks.dart';

/// What an order's paper says of itself: the title of its kind, in the document's language, and who issued it.
typedef OrderPaperHead = ({String kind, String issuedBy});

/// The data of [revision] of [order] to its customer for the `order` kind, under [letterhead] (the space's name and
/// address). [head] says the title of the order's kind, which heads the default layouts, and who issued it. The payment clauses ([quotePaymentClauseKeys]) are empty: the print lays the clauses of the terms the
/// revision names, else the customer's, over them.
Map<String, Object?> orderReportData(
  CustomerOrder order,
  OrderRevision revision, {
  required QuoteCustomer customer,
  required QuoteFormats format,
  required OrderPaperHead head,
  Map<String, Object?> letterhead = const {},
}) {
  final amounts = revision.amounts;
  final net = amounts.fold<int>(0, (sum, a) => sum + a.netCents);
  final tax = amounts.fold<int>(0, (sum, a) => sum + a.taxCents);
  return {
    ...letterhead,
    'order_kind': head.kind,
    'number': order.reference ?? '',
    'ordered': format.date(revision.orderedOn),
    'wanted': _day(revision.requestedOn, format),
    // the ship day the seller promised for the whole order; set without a revision, so read from the order
    'shipped': _day(order.ship.shipOn, format),
    'issued_by': head.issuedBy,
    'client_name': customer.name,
    'client_address': customer.address,
    'purchase_order': revision.buyerReference,
    'origin_quote': order.originQuoteReference ?? '',
    'order_discount': _orderDiscount(revision.header, format),
    ...deliveryTermData(revision.header.handover, revision.lines),
    'lines': [
      for (final (i, line) in revision.lines.indexed)
        {
          ...documentRow(line, i < amounts.length ? amounts[i] : null, format),
          ..._lineDays(revision, line, format),
          ..._lineReduction(line, format),
          // only a line whose article the customer has a code for carries it: any other prints as it always did
          'your_article': ?revision.lineCustomerCodes[line.lineId]?.code,
        },
    ],
    'net_total': format.money(net),
    'vat_total': format.money(tax),
    'has_vat': tax != 0,
    'vat': documentVatRows(revision.frozen, format),
    'total': format.money(revision.totals?.totalCents ?? net + tax),
    'note': revision.notes,
    for (final key in quotePaymentClauseKeys) key: '',
  };
}

/// How the goods of [revision] change hands and where they go, as [words] say it on the paper; an order without goods says
/// neither.
Map<String, Object?> orderHandoverData(OrderRevision revision, ({String mode, String address}) words) {
  final holdsGoods = revision.lines.any((line) => line.suppliesGoods);
  return {'handover': holdsGoods ? words.mode : '', 'ship_to': holdsGoods ? words.address : ''};
}

/// [day] as the print writes it; empty when there is none.
String _day(DateTime? day, QuoteFormats format) => day == null ? '' : format.date(day);

/// The discount on the whole order as the print writes it; empty when [header] names none, or none worth saying (0 %).
String _orderDiscount(CustomerOrderHeader header, QuoteFormats format) => switch (header.discountRate) {
  final percent? when percent > 0 => format.percent(percent.toDouble()),
  _ => '',
};

/// The days of [line] of [revision], as the server gave them: wanted by and ships on, each empty when there is none.
Map<String, Object?> _lineDays(OrderRevision revision, StandaloneLine line, QuoteFormats format) {
  final dates = revision.lineDates[line.lineId];
  return {'wanted': _day(dates?.requestedOn, format), 'shipped': _day(dates?.shipOn, format)};
}

/// What the price of [line] was reduced from, as the server gave it: its list price and the percentage taken off it,
/// each empty when there is none. A price at or above the list price says nothing of it to the customer.
Map<String, Object?> _lineReduction(StandaloneLine line, QuoteFormats format) {
  final list = line.price?.reducedFrom(line.unitPrice);
  final percent = list == null ? null : line.price?.percent?.toDouble();
  return {
    'list_price': list == null ? '' : format.price(list),
    'discount': percent == null ? '' : format.percent(percent),
  };
}

/// The payment clauses an order confirmation prints, from the [clauses] of its terms ([quotePaymentClauseKeys]): the
/// same, with the sentence [method] that says how the order will be paid after the payment terms, in one paragraph;
/// either may be empty. The method is no clause of the terms, so it is said after them and never changes their wording.
Map<String, Object?> orderClausesWithMethod(Map<String, Object?> clauses, String? method) => {
  for (final key in quotePaymentClauseKeys) key: clauses[key],
  _termsKey: termsWithMethod(clauses[_termsKey] as String?, method),
};

/// The clause of the payment terms, which the method follows.
const _termsKey = 'payment_terms';

/// The address an order confirmation is proposed to when it is shared: the e-mail of the contact the revision's
/// [header] names, else the customer's own [customerEmail]; null when neither holds one. The contact comes first: it is
/// the person the order says to talk to.
String? orderShareAddress(CustomerOrderHeader header, {required String customerEmail}) => [
  ?header.contact?.email,
  customerEmail,
].map((address) => address.trim()).where((address) => address.isNotEmpty).firstOrNull;
