// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When the tax of an Italian document falls due: the sentence it prints and its electronic invoice say the same, because
// both read what the document froze when it was issued. The settings of today decide neither.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

const _whenPaid = {'seller_country': 'IT', 'vat_exigibility': 'payment'};
const _whenIssued = {'seller_country': 'IT', 'vat_exigibility': 'invoice'};
const _goodsApart = {..._whenPaid, 'vat_exigibility_goods': 'delivery'};

const _seller = InvoiceParty(
  name: 'Spazio Prova S.r.l.',
  street: 'Via Roma 1',
  city: 'Milano',
  postalCode: '20121',
  country: 'IT',
  vatId: 'IT01234567897',
  vatRegime: 'vat_registered',
);
const _buyer = InvoiceParty(
  name: 'Studio Nord S.r.l.',
  street: 'Corso Italia 10',
  city: 'Torino',
  postalCode: '10121',
  country: 'IT',
  vatId: 'IT09876543217',
  endpointId: 'KRRH6B9',
);

/// A line of [net] cents before 22 % VAT: goods or a service, as the server freezes it.
InvoiceLine _line(String supply, int net) => invoiceLineFromSnapshot({
  'kind': supply,
  'label': supply,
  'amount_cents': net * 122 ~/ 100,
  'vat_percent': 22,
  'vat_category': 'S',
  'commercial': {
    'version': 1,
    'line_id': supply,
    if (net < 0) 'credits_line_id': 'of-$supply',
    'quantity': '1',
    'supply': supply,
    'unit': supply == 'goods'
        ? {'code': 'kg', 'un_ece_code': 'KGM', 'label': 'kg'}
        : {'code': 'hour', 'un_ece_code': 'HUR', 'label': 'h'},
    'unit_price': {'amount': '${net.abs() ~/ 100}', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '$net',
      'tax_minor': '${net * 22 ~/ 100}',
      'gross_minor': '${net * 122 ~/ 100}',
    },
  },
});

/// The business today: [cash] is its present choice, which no issued document may follow.
Workspace _business({required bool cash}) => Workspace(
  id: 'ws-1',
  name: 'Spazio Prova',
  countryCode: 'IT',
  currencyCode: 'EUR',
  timezone: 'Europe/Rome',
  inviteCode: 'CODE',
  vatRegime: 'vat_registered',
  invoiceLegal: {'vat_exigibility': cash ? 'payment' : 'invoice'},
);

/// An issued document of [lines] that froze [frozen]; one that [credits] gives an invoice back.
Invoice _document(Map<String, Object?> frozen, List<InvoiceLine> lines, {bool credits = false}) {
  final totals = <double, InvoiceVatTotal>{};
  for (final line in lines) {
    final before = totals[line.vatPercent];
    totals[line.vatPercent] = InvoiceVatTotal(
      percent: line.vatPercent,
      category: 'S',
      grossCents: (before?.grossCents ?? 0) + line.amountCents,
      netCents: (before?.netCents ?? 0) + line.authoritativeNetCents,
      vatCents: (before?.vatCents ?? 0) + line.amountCents - line.authoritativeNetCents,
    );
  }
  return Invoice(
    id: 'inv-1',
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: credits ? 'NC-7' : 'F-7',
    issuedAt: DateTime(2026, 12, 30),
    title: 'Dicembre',
    lines: lines,
    vatTotals: totals.values.toList(),
    totalCents: lines.fold(0, (sum, l) => sum + l.amountCents),
    currency: 'EUR',
    memberName: 'Studio Nord',
    memberAddress: '',
    workspaceName: 'Spazio Prova',
    workspaceAddress: '',
    issuerName: 'Ada',
    signature: 'f' * 64,
    sellerParty: _seller,
    buyerParty: _buyer,
    creditOfInvoiceId: credits ? 'inv-0' : null,
    legalSnapshot: {'schema': 1, ...frozen},
  );
}

/// The sentence [invoice] prints about when its tax falls due, for a business that has [cash] accounting today.
String _printed(Invoice invoice, {required bool cash}) => '${invoiceReportData(
  const ReportStrings(),
  invoice,
  reference: ActiveTaxReference.current,
  workspace: _business(cash: cash),
  proforma: false,
  copy: false,
)['vat_exigibility_mention']}';

/// What the file of [invoice] says: the regime of the seller, and per VAT total its taxable amount and when it falls due.
({String regime, List<String> due}) _filed(Invoice invoice) {
  final xml = XmlDocument.parse(
    buildChannelEInvoiceXml(
      EInvoiceFormat.fatturaPa,
      EInvoiceInput(
        paymentReferenceRules: installedPaymentReferenceRules,
        nationalRules: installedNationalInvoiceRules,
        invoice: invoice,
        seller: _seller,
        buyer: _buyer,
        reference: ActiveTaxReference.current,
        lineText: (line) => invoiceLineText(const ReportStrings(), line),
        preceding: invoice.creditOfInvoiceId == null
            ? null
            : PrecedingInvoice(number: 'F-0', issuedAt: DateTime(2026, 12)),
      ),
    ),
  );
  String one(XmlElement of, String name) => of.findElements(name).map((e) => e.innerText).join();
  return (
    regime: xml.findAllElements('RegimeFiscale').single.innerText,
    due: [
      for (final total in xml.findAllElements('DatiRiepilogo'))
        '${one(total, 'ImponibileImporto')} ${one(total, 'EsigibilitaIVA')}',
    ],
  );
}

void main() {
  const cashNote = 'IVA per cassa (art. 32-bis D.L. 83/2012).';
  final service = _line('general', 10000), goods = _line('goods', 5000);
  final serviceBack = _line('general', -10000), goodsBack = _line('goods', -5000);

  for (final credits in [false, true]) {
    final what = credits ? 'a credit note' : 'an invoice';
    final lines = credits ? [serviceBack, goodsBack] : [service, goods];

    test('$what with tax due when it is paid says so on paper and in the file', () {
      final document = _document(_whenPaid, lines, credits: credits);
      for (final today in [true, false]) {
        expect(_printed(document, cash: today), cashNote);
      }
      expect(_filed(document), (regime: 'RF17', due: ['150.00 D']).matcher);
    });

    test('$what with tax due when it is issued says nothing of cash, on paper or in the file', () {
      final document = _document(_whenIssued, lines, credits: credits);
      for (final today in [true, false]) {
        expect(_printed(document, cash: today), isNot(contains('cassa')));
      }
      expect(_filed(document), (regime: 'RF01', due: ['150.00 I']).matcher);
    });

    test('$what with goods due at delivery names the rule of its services, and the file cuts the total', () {
      final document = _document(_goodsApart, lines, credits: credits);
      expect(_printed(document, cash: false), cashNote, reason: 'Italy has no words for services alone');
      expect(_filed(document), (regime: 'RF17', due: ['100.00 D', '50.00 I']).matcher);
    });

    test('$what of goods alone, due at delivery, has no sentence and no tax that waits', () {
      final document = _document(_goodsApart, [lines.last], credits: credits);
      expect(_printed(document, cash: true), isEmpty);
      expect(_filed(document).due, ['50.00 I']);
    });
  }

  test('an invoice that froze nothing says nothing of cash in its file', () {
    final document = _document(_whenPaid, [service]).copyWith(legalSnapshot: null);
    expect(_filed(document), (regime: 'RF01', due: ['100.00 I']).matcher);
  });
}

/// Compares the regime and, entry by entry, the totals: a record holds its list by identity.
extension on ({String regime, List<String> due}) {
  Matcher get matcher => isA<({String regime, List<String> due})>()
      .having((f) => f.regime, 'regime', regime)
      .having((f) => f.due, 'due', due);
}
