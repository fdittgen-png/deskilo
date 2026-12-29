// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Everything the French sales report can say about the invoices of a business, each thing on its day, before a month is
// cut out of it: the sales, the money, and the documents that cannot be sorted. The report of a month and the list of
// the months to choose from are read from the same events, so no month is offered that the report has nothing for, and
// none is missing.
//
// A sale of services stands on the day of its invoice, also when its VAT falls due with the money: the specification has
// one block for the sales and another for the money. Goods stand on the day of their delivery. A deposit is money and
// stands on the day the return has its VAT on: the day it came. Where the seller chose to owe the VAT with the invoice,
// that is the day of the deposit invoice, and a deposit for a service is then a sale like the service itself.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;

import 'fr_ereporting_capacity.dart';
import 'fr_ereporting_supply.dart';

/// What the reporting is judged by: the country whose businesses an
/// e-invoice already reports (from the installed VAT filing add-on) and
/// whether the seller's VAT on services falls due on receipts.
class EReportingBasis {
  /// The rules of a seller reporting from [homeCountry].
  const EReportingBasis({required this.homeCountry, this.onReceipts = true});

  /// The country whose own businesses are left to their e-invoice.
  final String homeCountry;

  /// Whether the money for services is reported.
  final bool onReceipts;
}

/// One reported sale: a day, a supply category and a rate of one invoice.
typedef FrSaleEvent = ({String invoiceId, DateTime on, String category, double percent, int netCents, int vatCents});

/// A document that cannot be sorted, with the days it would be reported on: [always] says why on every one of them,
/// [withMoney] what is added on the days of its money.
typedef _OpenDocument = ({
  Invoice invoice,
  List<FrUnresolvedReason> always,
  List<FrUnresolvedReason> withMoney,
  Set<DateTime> saleDays,
  Set<DateTime> moneyDays,
});

/// The events of the report over all time.
class FrReportEvents {
  const FrReportEvents._(this._documents, this._sales, this._money, this._open, {required this.onReceipts});

  /// Whether the VAT of services falls due with the money, so that their payments are reported.
  final bool onReceipts;

  /// Reads the events from the accounting view's [invoices], [matches] and [instalments], the arguments of
  /// [vatTaxPointLedger].
  factory FrReportEvents.of(
    Iterable<Invoice> invoices, {
    required TaxReferenceSet reference,
    required DateTime Function(DateTime instant) dayOf,
    required EReportingBasis basis,
    Map<String, InvoiceMatch> matches = const {},
    Map<String, List<TaxPointPayment>> instalments = const {},
  }) {
    final documents = <String, ({Invoice invoice, FrBuyerKind buyer})>{};
    final plainSales = <FrSaleEvent>[];
    final lineSales = <FrSaleEvent>[];
    final money = <VatTaxPointAmount>[];
    final open = <_OpenDocument>[];
    List<VatTaxPointAmount> receivedOn(Invoice invoice) => vatTaxPointLedger(
      [_byOneRule(invoice)],
      matches: matches,
      instalments: instalments,
      basis: VatTaxPointBasis.receipt,
      reference: reference,
      dayOf: dayOf,
    );
    // neither is a sale: a voided document counts for nothing, a grouping for the invoices it groups
    for (final i in invoices.where((i) => !i.isVoided && i.kind != InvoiceKind.settlement)) {
      final FrBuyerClass(:kind, :reasons) = classifyFrBuyer(i, basis.homeCountry);
      if (kind == FrBuyerKind.b2bDomestic) continue;
      final issued = dayOf(i.issuedAt);
      // a buyer who is not known is read as a person for the days alone: nothing of the document is reported
      final supply = frSupplyOf(
        i,
        kind ?? FrBuyerKind.b2c,
        issued: issued,
        onReceipts: basis.onReceipts || i.legalSnapshot?[_exigibilityKey] == 'payment',
      );
      final owed = basis.onReceipts || supply.asksDeposit
          ? receivedOn(i)
          : const <VatTaxPointAmount>[];
      final (:always, :withMoney) = kind == null
          ? (always: reasons, withMoney: const <FrUnresolvedReason>[])
          : (always: supply.reasons, withMoney: supply.moneyReasons);
      open.add((
        invoice: i,
        always: always,
        withMoney: withMoney,
        saleDays: {issued, for (final s in supply.sales) s.on},
        moneyDays: {for (final m in owed) m.on},
      ));
      if (kind == null || always.isNotEmpty) continue;
      documents[i.id] = (invoice: i, buyer: kind);
      final fromLines = supply.hasGoods || supply.asksDeposit;
      (fromLines ? lineSales : plainSales).addAll(
        fromLines ? _salesOfLines(i, supply) : _salesOfInvoice(i, reference: reference, dayOf: dayOf),
      );
      // goods fall due on delivery: their money is no payment data
      if (!supply.hasGoods) money.addAll(owed);
    }
    return FrReportEvents._(documents, [...plainSales, ...lineSales], money, [
      for (final o in open)
        if (o.always.isNotEmpty || o.withMoney.isNotEmpty) o,
    ], onReceipts: basis.onReceipts);
  }

  /// Each invoice that is reported, with how its buyer was sorted.
  final Map<String, ({Invoice invoice, FrBuyerKind buyer})> _documents;
  final List<FrSaleEvent> _sales;
  final List<VatTaxPointAmount> _money;
  final List<_OpenDocument> _open;

  /// The reported invoice [id], and how its buyer was sorted.
  ({Invoice invoice, FrBuyerKind buyer}) documentOf(String id) => _documents[id]!;

  /// The first day of every month with a sale, a payment or a document that cannot be sorted, the latest first. The last
  /// ones count too: their month cannot be reported before they are put right, and a month that is not offered would
  /// hide that.
  List<DateTime> get months {
    final firsts = {
      for (final on in [
        for (final s in _sales) s.on,
        for (final m in _money) m.on,
        for (final o in _open) ...[if (o.always.isNotEmpty) ...o.saleDays, ...o.moneyDays],
      ])
        DateTime(on.year, on.month),
    };
    return firsts.toList()..sort((a, b) => b.compareTo(a));
  }

  /// What falls into [start]..[end], both inclusive days. A document that is open there reports nothing there.
  ({List<FrSaleEvent> sales, List<VatTaxPointAmount> money, List<FrUnresolved> unresolved}) within(DateTime start, DateTime end) {
    final from = DateTime(start.year, start.month, start.day);
    final to = DateTime(end.year, end.month, end.day);
    bool inside(DateTime on) => !on.isBefore(from) && !on.isAfter(to);
    final unresolved = <String, FrUnresolved>{};
    for (final o in _open) {
      final paid = o.moneyDays.any(inside);
      final reasons = [
        if (paid || o.saleDays.any(inside)) ...o.always,
        if (paid) ...o.withMoney,
      ];
      if (reasons.isEmpty) continue;
      unresolved[o.invoice.id] = FrUnresolved(invoiceId: o.invoice.id, number: o.invoice.number, reasons: reasons);
    }
    return (
      sales: [
        for (final s in _sales)
          if (inside(s.on) && !unresolved.containsKey(s.invoiceId)) s,
      ],
      money: [
        for (final m in _money)
          if (inside(m.on) && !unresolved.containsKey(m.invoiceId)) m,
      ],
      unresolved: unresolved.values.toList(),
    );
  }
}

/// The sales the lines of [invoice] state, for one with goods or a deposit: each on its own day.
Iterable<FrSaleEvent> _salesOfLines(Invoice invoice, FrSupply supply) => supply.sales.map(
  (s) => (
    invoiceId: invoice.id,
    on: s.on,
    category: s.category,
    percent: s.percent,
    netCents: s.netCents,
    vatCents: s.vatCents,
  ),
);

/// The sales of an [invoice] with nothing but services, from the ledger, on the day it was issued.
Iterable<FrSaleEvent> _salesOfInvoice(
  Invoice invoice, {
  required TaxReferenceSet reference,
  required DateTime Function(DateTime instant) dayOf,
}) => vatTaxPointLedger([_onInvoiceDay(invoice)], reference: reference, dayOf: dayOf).map(
  (a) => (
    invoiceId: invoice.id,
    on: a.on,
    category: frServiceCategory(a.percent),
    percent: a.percent,
    netCents: a.netCents,
    vatCents: a.vatCents,
  ),
);

/// [invoice] without the day it froze for its goods. The report dates goods by
/// the day on their line and asks the ledger about services and money only; with
/// that day the ledger would answer with a delivery where money is asked for.
Invoice _byOneRule(Invoice invoice) => _without(invoice, const {goodsExigibilityKey});

/// [invoice] as a sale and not as a tax: without what it froze about the day its VAT falls due, the ledger answers with
/// the day it was issued.
Invoice _onInvoiceDay(Invoice invoice) => _without(invoice, const {goodsExigibilityKey, _exigibilityKey});

/// The key of the legal snapshot that says when the VAT of the invoice falls due.
const _exigibilityKey = 'vat_exigibility';

/// [invoice] without the [keys] of its legal snapshot.
Invoice _without(Invoice invoice, Set<String> keys) => !keys.any((k) => invoice.legalSnapshot?.containsKey(k) ?? false)
    ? invoice
    : invoice.copyWith(legalSnapshot: {...?invoice.legalSnapshot}..removeWhere((k, _) => keys.contains(k)));
