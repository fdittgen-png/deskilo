// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — FRANCE E-REPORTING, generated from the tax-point engine.
//
// From the French reform a seller reports to the DGFiP, through its
// plateforme agréée, what an e-invoice does not carry:
//
//  * TRANSACTION data of the sales that are not a domestic B2B invoice:
//    sales to private persons (B2C, aggregated per day, category and
//    rate) and sales to a business abroad (B2B international, one line
//    per invoice);
//  * PAYMENT data of services whose VAT falls due on receipt: the money
//    received per day and rate (B2C aggregated, B2B international per
//    invoice). A seller that opted for the débits owes no payment data.
//
// A legacy line is a service: the transaction category is TPS1 (taxable
// services) or TNT1 (not taxable in France: a zero rate). A commercial line
// states its supply, and goods are reported as TLB1 from the frozen
// amounts, apart from services at the same rate (fr_ereporting_supply.dart).
//
// Both flows are read from [vatTaxPointLedger] and from the lines it reads,
// so the e-reporting, the VAT return and the FEC cannot disagree about one
// cent: the sales on the day of the invoice or of the delivery, the payments
// on the day the money arrives (fr_ereporting_events.dart). A domestic B2B
// sale (a buyer with a French VAT id) is reported by its e-invoice and is
// left out here.
//
// Pure Dart. [FrEReport.toXml] writes the report in the structure of
// the DGFiP external specification's flows 10.1-10.4; the field names a
// given plateforme agréée maps from it are its own, and the live
// round-trip waits on a PA sandbox.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:xml/xml.dart';

import 'fr_ereporting_capacity.dart';
import 'fr_ereporting_events.dart';
import 'fr_ereporting_supply.dart';
import 'fr_ereporting_till.dart';
import 'till_in_returns.dart';

export 'fr_ereporting_events.dart' show EReportingBasis;

/// One transaction line: a day, a category and a rate — and, for the
/// international B2B flow, the invoice behind it.
class FrTransaction {
  const FrTransaction({
    required this.on,
    required this.category,
    required this.percent,
    required this.netCents,
    required this.vatCents,
    this.count = 1,
    this.invoiceNumber = '',
    this.buyerCountry = '',
    this.buyerVatId = '',
    this.typeCode = '',
  });

  final DateTime on;

  /// The kind of sale; empty for a deposit, which is none of the four kinds.
  final String category;
  final double percent;
  final int netCents;
  final int vatCents;

  /// The documents folded into an aggregated line.
  final int count;
  final String invoiceNumber;
  final String buyerCountry;
  final String buyerVatId;

  /// The type of the document of a deposit (386, or 381 for its credit note);
  /// empty for a sale, whose [category] says what it is.
  final String typeCode;

  /// The elements of the line in the file, in the order of the flow, amounts in [currency].
  Map<String, String> _leavesOf(String currency) => {
    'Date': isoDay(on),
    if (category.isNotEmpty) 'Category': category,
    'VatRate': percentText(percent),
    'TaxableAmount': minorToText(netCents, currency),
    'TaxAmount': minorToText(vatCents, currency),
    if (invoiceNumber.isEmpty)
      'Count': '$count'
    else ...{
      'InvoiceNumber': invoiceNumber,
      if (typeCode.isNotEmpty) 'InvoiceTypeCode': typeCode,
      'BuyerCountry': buyerCountry,
      'BuyerVatId': buyerVatId,
    },
  };
}

/// Money received on a service or a deposit, per day and rate.
class FrPayment {
  const FrPayment({
    required this.on,
    required this.percent,
    required this.grossCents,
    required this.vatCents,
    this.invoiceNumber = '',
    this.buyerCountry = '',
    this.buyerVatId = '',
  });

  final DateTime on;
  final double percent;
  final int grossCents;
  final int vatCents;
  final String invoiceNumber;
  final String buyerCountry;
  final String buyerVatId;
}

/// The e-reporting of one period.
class FrEReport {
  const FrEReport({
    required this.start,
    required this.end,
    required this.currency,
    required this.b2cTransactions,
    required this.internationalTransactions,
    required this.b2cPayments,
    required this.internationalPayments,
    this.unresolved = const [],
  });

  final DateTime start;
  final DateTime end;
  final String currency;

  /// Flux 10.3 — aggregated per day, category and rate.
  final List<FrTransaction> b2cTransactions;

  /// Flux 10.1 — one line per invoice and rate.
  final List<FrTransaction> internationalTransactions;

  /// Flux 10.4 — aggregated per day and rate.
  final List<FrPayment> b2cPayments;

  /// Flux 10.2 — one line per invoice, day and rate.
  final List<FrPayment> internationalPayments;

  /// #4163 -- the in-scope documents whose buyer could not be sorted from
  /// their frozen facts. A report with any is not complete: it is a
  /// diagnostic, never a payload.
  final List<FrUnresolved> unresolved;

  bool get isComplete => unresolved.isEmpty;

  bool get isEmpty =>
      b2cTransactions.isEmpty &&
      internationalTransactions.isEmpty &&
      b2cPayments.isEmpty &&
      internationalPayments.isEmpty;

  /// The report in the flows' structure, amounts with a dot, dates ISO.
  String toXml() {
    if (!isComplete) {
      throw StateError(
        'the e-reporting is incomplete: ${unresolved.map((u) => u.number).join(', ')}',
      );
    }
    String amount(int cents) => minorToText(cents, currency);
    final builder = XmlBuilder()
      ..processing('xml', 'version="1.0" encoding="UTF-8"');
    void leaf(String name, String text) => builder.element(name, nest: text);
    builder.element(
      'Report',
      nest: () {
        builder.element(
          'Period',
          nest: () {
            builder.element('Start', nest: isoDay(start));
            leaf('End', isoDay(end));
            leaf('Currency', currency);
          },
        );
        void transactions(String name, List<FrTransaction> list) {
          if (list.isEmpty) return;
          builder.element(
            name,
            nest: () {
              for (final t in list) {
                builder.element(
                  'Transaction',
                  nest: () => t._leavesOf(currency).forEach(leaf),
                );
              }
            },
          );
        }

        void payments(String name, List<FrPayment> list) {
          if (list.isEmpty) return;
          builder.element(
            name,
            nest: () {
              for (final p in list) {
                builder.element(
                  'Payment',
                  nest: () {
                    builder.element('Date', nest: isoDay(p.on));
                    leaf('VatRate', percentText(p.percent));
                    leaf('Amount', amount(p.grossCents));
                    leaf('TaxAmount', amount(p.vatCents));
                    if (p.invoiceNumber.isNotEmpty) {
                      leaf('InvoiceNumber', p.invoiceNumber);
                      leaf('BuyerCountry', p.buyerCountry);
                      leaf('BuyerVatId', p.buyerVatId);
                    }
                  },
                );
              }
            },
          );
        }

        transactions('InternationalB2BTransactions', internationalTransactions);
        transactions('B2CTransactions', b2cTransactions);
        payments('InternationalB2BPayments', internationalPayments);
        payments('B2CPayments', b2cPayments);
      },
    );
    return builder.buildDocument().toXmlString(pretty: true);
  }
}

/// The report of [start]..[end] cut out of [events], for whoever has read them already to know the months, with what the
/// [till] sold to private persons on these days.
FrEReport frEReportOf(
  FrReportEvents events, {
  required DateTime start,
  required DateTime end,
  required String currency,
  TillInReturns? till,
}) {
  final (:sales, :money, :unresolved) = events.within(start, end);
  bool inside(DateTime day) => !day.isBefore(start) && !day.isAfter(end);
  final sold = till?.days.where((d) => inside(d.day)) ?? const <TillReportDay>[];
  final paid = events.onReceipts ? till?.money.where((d) => inside(d.day)) : null;
  final b2cSales = <(DateTime, String, double), FrTransaction>{};
  final intlSales = <FrTransaction>[];
  for (final a in sales) {
    final category = a.category;
    final (:invoice, :buyer) = events.documentOf(a.invoiceId);
    if (buyer == FrBuyerKind.b2c) {
      final key = (a.on, category, a.percent);
      final seen = b2cSales[key];
      b2cSales[key] = FrTransaction(
        on: a.on,
        category: category,
        percent: a.percent,
        netCents: (seen?.netCents ?? 0) + a.netCents,
        vatCents: (seen?.vatCents ?? 0) + a.vatCents,
        count: (seen?.count ?? 0) + 1,
      );
    } else {
      intlSales.add(
        FrTransaction(
          on: a.on,
          category: category,
          percent: a.percent,
          netCents: a.netCents,
          vatCents: a.vatCents,
          invoiceNumber: invoice.number,
          buyerCountry: invoice.buyerParty?.country ?? '',
          buyerVatId: invoice.buyerParty?.vatId ?? '',
          typeCode: category.isNotEmpty ? '' : (invoice.isCreditNote ? '381' : '386'),
        ),
      );
    }
  }

  for (final d in sold) {
    final category = frTillCategory(goods: d.goods, percent: d.percent);
    final seen = b2cSales[(d.day, category, d.percent)];
    b2cSales[(d.day, category, d.percent)] = FrTransaction(
      on: d.day,
      category: category,
      percent: d.percent,
      netCents: (seen?.netCents ?? 0) + d.netCents,
      vatCents: (seen?.vatCents ?? 0) + d.taxCents,
      count: (seen?.count ?? 0) + d.receipts,
    );
  }

  final received = _receipts(events, money, paid ?? const []);

  return FrEReport(
    unresolved: [...unresolved, if (till != null) ...frTillUnresolved(till, inside)],
    start: start,
    end: end,
    currency: currency,
    b2cTransactions: b2cSales.values.toList()
      ..sort((a, b) => _byDayThenRate(a.on, b.on, a.percent, b.percent)),
    internationalTransactions: intlSales
      ..sort((a, b) => _byDayThenNumber(a.on, b.on, a.invoiceNumber, b.invoiceNumber)),
    b2cPayments: received.b2c
      ..sort((a, b) => _byDayThenRate(a.on, b.on, a.percent, b.percent)),
    internationalPayments: received.international
      ..sort((a, b) => _byDayThenNumber(a.on, b.on, a.invoiceNumber, b.invoiceNumber)),
  );
}

/// Day first, then the higher rate first.
int _byDayThenRate(DateTime a, DateTime b, double ratea, double rateb) {
  final d = a.compareTo(b);
  return d != 0 ? d : rateb.compareTo(ratea);
}

/// Day first, then the invoice number.
int _byDayThenNumber(DateTime a, DateTime b, String numa, String numb) {
  final d = a.compareTo(b);
  return d != 0 ? d : compareDocumentNumbers(numa, numb);
}

/// The money received, from the tax-point [receipts] of services and deposits
/// and from the [till]: private customers aggregated per day and rate,
/// businesses abroad per invoice.
({List<FrPayment> b2c, List<FrPayment> international}) _receipts(
  FrReportEvents events,
  Iterable<VatTaxPointAmount> receipts,
  Iterable<TillReportMoney> till,
) {
  final b2c = <(DateTime, double), FrPayment>{};
  final international = <FrPayment>[];
  for (final a in receipts) {
    final (:invoice, :buyer) = events.documentOf(a.invoiceId);
    if (buyer == FrBuyerKind.b2c) {
      final key = (a.on, a.percent);
      final seen = b2c[key];
      b2c[key] = FrPayment(
        on: a.on,
        percent: a.percent,
        grossCents: (seen?.grossCents ?? 0) + a.grossCents,
        vatCents: (seen?.vatCents ?? 0) + a.vatCents,
      );
    } else {
      international.add(
        FrPayment(
          on: a.on,
          percent: a.percent,
          grossCents: a.grossCents,
          vatCents: a.vatCents,
          invoiceNumber: invoice.number,
          buyerCountry: invoice.buyerParty?.country ?? '',
          buyerVatId: invoice.buyerParty?.vatId ?? '',
        ),
      );
    }
  }
  for (final d in till) {
    final seen = b2c[(d.day, d.percent)];
    b2c[(d.day, d.percent)] = FrPayment(
      on: d.day,
      percent: d.percent,
      grossCents: (seen?.grossCents ?? 0) + d.grossCents,
      vatCents: (seen?.vatCents ?? 0) + d.taxCents,
    );
  }
  return (b2c: b2c.values.toList(), international: international);
}
