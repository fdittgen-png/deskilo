// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A credit note without VAT gives a supply back in every format, whatever the reason the VAT is missing; only a line that
// is money (a payment, a credit applied, an expense paid back) keeps it from being sent. The amounts are worked out by hand.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../helpers/building_abroad_documents.dart';
import '../../helpers/credit_note_without_vat_documents.dart';

/// [invoice] as the channel sends it in [format], parsed.
XmlDocument _channel(EInvoiceFormat format, Invoice invoice) =>
    XmlDocument.parse(buildChannelEInvoiceXml(format, inputWithoutVat(invoice)));

/// The texts of the elements [tag] of [node], in document order.
List<String> _all(XmlNode node, String tag) => [
  for (final e in node.descendantElements)
    if (e.name.local == tag) e.innerText,
];

/// The first text of [tag] in every element [group] of [node].
List<String> _each(XmlNode node, String group, String tag) => [
  for (final e in node.descendantElements)
    if (e.name.local == group) _all(e, tag).first,
];

/// The totals every writer reads for [invoice].
EInvoiceTotals _totals(Invoice invoice) => eInvoiceTotalsOf(
  invoice: invoice,
  seller: invoice.sellerParty!,
  buyer: invoice.buyerParty!,
  reference: ActiveTaxReference.current,
  rules: installedNationalInvoiceRules,
);

/// What the check refuses on [invoice].
List<EInvoiceGap> _refused(Invoice invoice) => checkEInvoiceReadiness(
  account: installedInvoiceAccount(),
  invoice: invoice,
  seller: invoice.sellerParty!,
  buyer: invoice.buyerParty!,
  reference: ActiveTaxReference.current,
).blocking;

/// A line of a member's month: [kind] and [cents], without a rate, with the frozen [text] facts of its label.
InvoiceLine _monthLine(String kind, int cents, {Map<String, Object?>? text}) =>
    InvoiceLine(kind: kind, label: 'Line', amountCents: cents, vatCategory: 'E', text: text);

/// The facts the server freezes on the line that cancels the charge of a rental.
const _cancelled = {'kind': 'cancelled', 'version': 1, 'values': <String, Object?>{}};

void main() {
  final exempt = noVatReasons['exempt supply']!;

  for (final MapEntry(key: name, value: reason) in noVatReasons.entries) {
    group('a credit note of 40.00 without VAT, $name:', () {
      Invoice credit(String seller) => documentWithoutVat(seller, reason, [abroadLine(-4000, category: reason.category)]);

      test('the figures are the supply given back, and no money', () {
        final t = _totals(credit('IT'));
        expect((t.supplies.length, t.charges.length), (1, 1));
        expect((t.netCents, t.taxCents, t.chargesCents), (-4000, 0, -4000));
        expect((t.moneyCents, t.prepaidCents), (0, 0));
      });

      test('it is ready where the invoice it credits was', () {
        final invoice = documentWithoutVat('IT', reason, [abroadLine(4000, category: reason.category)]);
        expect(_refused(credit('IT')), _refused(invoice));
        if (reason.regime != 'vat_registered') expect(_refused(credit('IT')), isEmpty);
      });

      test('UBL states one line and the total', () {
        final d = XmlDocument.parse(buildInvoiceUbl(inputWithoutVat(credit('IT'))));
        expect(d.rootElement.name.local, 'CreditNote');
        expect(_each(d, 'CreditNoteLine', 'LineExtensionAmount'), ['40.00']);
        expect(_all(d, 'TaxableAmount'), ['40.00']);
        expect(_each(d, 'TaxCategory', 'ID'), [reason.category]);
        expect((_all(d, 'TaxInclusiveAmount').single, _all(d, 'PayableAmount').single), ('40.00', '40.00'));
        expect(_all(d, 'PrepaidAmount'), isEmpty);
      });

      test('CII states one line and the total', () {
        final d = XmlDocument.parse(buildInvoiceCii(inputWithoutVat(credit('IT'))));
        expect(_each(d, 'ExchangedDocument', 'TypeCode'), ['381']);
        expect(_each(d, 'IncludedSupplyChainTradeLineItem', 'LineTotalAmount'), ['40.00']);
        expect(_all(d, 'BasisAmount').last, '40.00');
        expect((_all(d, 'GrandTotalAmount').single, _all(d, 'DuePayableAmount').single), ('40.00', '40.00'));
        expect(_all(d, 'TotalPrepaidAmount'), isEmpty);
      });

      test('FatturaPA is a TD04 with its line, KSeF a correction with its line', () {
        final it = _channel(EInvoiceFormat.fatturaPa, credit('IT'));
        expect(_all(it, 'TipoDocumento'), ['TD04']);
        expect(_all(it, 'PrezzoTotale').map(double.parse), [40]);
        expect((_all(it, 'ImponibileImporto').single, _all(it, 'Imposta').single), ('40.00', '0.00'));
        final pl = _channel(EInvoiceFormat.ksefFa3, credit('PL'));
        expect(_all(pl, 'RodzajFaktury'), ['KOR']);
        expect(_all(pl, 'P_11').map(double.parse), [-40]);
        expect(double.parse(_all(pl, 'P_15').single), -40);
      });
    });
  }

  test('a credit note with and without VAT states both lines and both totals', () {
    // 122.00 at 22 % is 100.00 net and 22.00 VAT, beside 40.00 exempt: 140.00 net, 162.00 in all
    final invoice = mixedCreditNote('IT', 22);
    expect(_refused(invoice), isEmpty);
    final ubl = XmlDocument.parse(buildInvoiceUbl(inputWithoutVat(invoice)));
    expect(_each(ubl, 'CreditNoteLine', 'LineExtensionAmount'), ['100.00', '40.00']);
    expect(_all(ubl, 'TaxableAmount'), ['100.00', '40.00']);
    expect((_all(ubl, 'TaxExclusiveAmount').single, _all(ubl, 'PayableAmount').single), ('140.00', '162.00'));
    final cii = XmlDocument.parse(buildInvoiceCii(inputWithoutVat(invoice)));
    expect(_each(cii, 'IncludedSupplyChainTradeLineItem', 'LineTotalAmount'), ['100.00', '40.00']);
    expect((_all(cii, 'TaxBasisTotalAmount').single, _all(cii, 'GrandTotalAmount').single), ('140.00', '162.00'));
    expect(_all(_channel(EInvoiceFormat.fatturaPa, invoice), 'ImponibileImporto'), ['100.00', '40.00']);
  });

  group('what stays refused:', () {
    for (final kind in ['payment', 'expense', 'adjustment']) {
      test('a credit note that nets a line of the kind $kind', () {
        final invoice = documentWithoutVat('IT', exempt, [_monthLine('subscription', 1000), _monthLine(kind, -5000)]).copyWith(
          creditOfInvoiceId: null,
          vatTotals: const [InvoiceVatTotal(percent: 0, category: 'E', grossCents: 1000, netCents: 1000, vatCents: 0)],
        );
        expect(_refused(invoice), [EInvoiceGap.creditNoteWithPayments]);
        expect(_totals(invoice).moneyCents, 5000);
        expect(() => buildInvoiceUbl(inputWithoutVat(invoice)), throwsArgumentError);
      });
    }

    test('a payment beside a supply given back', () {
      final invoice = documentWithoutVat('IT', exempt, [abroadLine(-4000, category: 'E'), _monthLine('payment', -1000)]).copyWith(
        vatTotals: const [InvoiceVatTotal(percent: 0, category: 'E', grossCents: -4000, netCents: -4000, vatCents: 0)],
      );
      expect(_refused(invoice), [EInvoiceGap.creditNoteWithPayments]);
      expect(_totals(invoice).moneyCents, 1000);
    });

    test('a line of the first documents, which says nothing of what it is', () {
      final invoice = documentWithoutVat('IT', exempt, [const InvoiceLine(label: 'Avoir', amountCents: -4000)]);
      expect(_refused(invoice), contains(EInvoiceGap.creditNoteWithPayments));
    });

    test('a supply given back that the issued breakdown leaves out', () {
      final invoice = documentWithoutVat('IT', exempt, [abroadLine(1000, category: 'E'), abroadLine(-4000, category: 'E')]).copyWith(
        vatTotals: const [InvoiceVatTotal(percent: 0, category: 'E', grossCents: 1000, netCents: 1000, vatCents: 0)],
      );
      expect(_refused(invoice), [EInvoiceGap.creditNoteWithPayments]);
      expect(() => buildInvoiceUbl(inputWithoutVat(invoice)), throwsArgumentError);
    });
  });

  test('the cancelled charge of a rental is a supply given back, not a credit applied', () {
    final invoice = documentWithoutVat('IT', exempt, [
      _monthLine('adjustment', -4000, text: _cancelled),
    ]).copyWith(creditOfInvoiceId: null, vatTotals: const []);
    expect(_refused(invoice), isEmpty);
    final ubl = XmlDocument.parse(buildInvoiceUbl(inputWithoutVat(invoice)));
    expect(_all(ubl, 'TaxableAmount'), ['40.00'], reason: 'no breakdown was issued: it is the sum of the lines');
    expect(_all(ubl, 'PayableAmount'), ['40.00']);
  });

  test('an invoice with a payment taken off is what it was', () {
    final invoice = documentWithoutVat('IT', exempt, [_monthLine('subscription', 10000), _monthLine('payment', -3000)]).copyWith(
      vatTotals: const [InvoiceVatTotal(percent: 0, category: 'E', grossCents: 10000, netCents: 10000, vatCents: 0)],
    );
    expect(_refused(invoice), isEmpty);
    final ubl = XmlDocument.parse(buildInvoiceUbl(inputWithoutVat(invoice)));
    expect(ubl.rootElement.name.local, 'Invoice');
    expect(_each(ubl, 'InvoiceLine', 'LineExtensionAmount'), ['100.00']);
    expect((_all(ubl, 'PrepaidAmount').single, _all(ubl, 'PayableAmount').single), ('30.00', '70.00'));
    final cii = XmlDocument.parse(buildInvoiceCii(inputWithoutVat(invoice)));
    expect((_all(cii, 'GrandTotalAmount').single, _all(cii, 'TotalPrepaidAmount').single), ('100.00', '30.00'));
    // on an invoice every negative line without a rate stays money, whatever its kind
    final service = documentWithoutVat('IT', exempt, [abroadLine(10000, category: 'E'), abroadLine(-3000, category: 'E')]);
    expect((_totals(service).supplies.length, _totals(service).moneyCents), (1, 3000));
  });
}
