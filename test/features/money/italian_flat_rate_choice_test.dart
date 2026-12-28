// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An Italian association without VAT that is under art. 86 says so on paper and in its electronic invoice. Both read what the
// invoice froze; the file has the code of that regime only from the day the exchange system takes it.
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_answer_fields.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../helpers/pump_app.dart';

const _art86 = "Operazione senza applicazione dell'IVA ai sensi dell'art. 86, D.Lgs. 117/2017.";
const _ordinaryNote = "Operazione senza applicazione dell'IVA ai sensi dell'art. 1, commi 54-89, L. 190/2014.";
const _ordinary = {'schema': 1, 'seller_country': 'IT', 'vat_exigibility': 'invoice'};
const _chosen = {..._ordinary, 'flat_rate_regime': 'associations'};

/// The seller, [regime] being how it stands towards VAT.
InvoiceParty _seller(String regime) => InvoiceParty(
  name: 'Circolo Prova APS',
  street: 'Via Roma 1',
  city: 'Milano',
  postalCode: '20121',
  country: 'IT',
  vatId: 'IT01234567897',
  vatRegime: regime,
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

/// The business today; [choice] is its present answer, which no issued document may follow.
Workspace _business([String choice = '']) => Workspace(
  id: 'ws-1',
  name: 'Circolo Prova',
  countryCode: 'IT',
  currencyCode: 'EUR',
  timezone: 'Europe/Rome',
  inviteCode: 'CODE',
  vatRegime: 'exempt',
  invoiceLegal: {if (choice.isNotEmpty) 'flat_rate_regime': choice},
);

/// An invoice of 20 December 2026 that froze [legal], or a credit note of January with the notes of that invoice.
Invoice _invoice(Map<String, Object?>? legal, {bool credit = false, String regime = 'exempt'}) {
  final cents = credit ? -10000 : 10000;
  return Invoice(
    id: credit ? 'cn-1' : 'inv-1',
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: credit ? 'NC-1' : 'F-9',
    issuedAt: credit ? DateTime(2027, 1, 12) : DateTime(2026, 12, 20),
    title: 'Quota',
    lines: [invoiceLineFromSnapshot({'kind': 'service', 'label': 'Quota', 'amount_cents': cents, 'vat_percent': 0, 'vat_category': 'E'})],
    vatTotals: [InvoiceVatTotal(percent: 0, category: 'E', grossCents: cents, netCents: cents, vatCents: 0)],
    totalCents: cents,
    currency: 'EUR',
    memberName: 'Studio Nord',
    memberAddress: '',
    workspaceName: 'Circolo Prova',
    workspaceAddress: '',
    issuerName: 'Ada',
    signature: 'f' * 64,
    sellerParty: _seller(regime),
    buyerParty: _buyer,
    creditOfInvoiceId: credit ? 'inv-1' : null,
    legalSnapshot: legal == null ? null : {...legal, if (credit) 'notes_on': '2026-12-20'},
  );
}

/// The note [invoice] prints while the business answers [today], without the line of the stamp duty under it.
String _printed(Invoice invoice, {String today = ''}) => '${invoiceReportData(
  const ReportStrings(),
  invoice,
  reference: ActiveTaxReference.current,
  workspace: _business(today),
  proforma: false,
  copy: false,
)['exemption_reason']}'.split('\n').first;

/// The regime the electronic invoice of [invoice] states when it is made on [day].
String _stated(Invoice invoice, String day, {String regime = 'exempt'}) => XmlDocument.parse(
  buildChannelEInvoiceXml(
    EInvoiceFormat.fatturaPa,
    EInvoiceInput(
      paymentReferenceRules: installedPaymentReferenceRules,
      nationalRules: installedNationalInvoiceRules,
      invoice: invoice,
      seller: _seller(regime),
      buyer: _buyer,
      lineText: (line) => line.label,
      reference: ActiveTaxReference.current,
      preceding: invoice.isCreditNote ? PrecedingInvoice(number: 'F-9', issuedAt: DateTime(2026, 12, 20)) : null,
    ),
    madeOn: day,
  ),
).findAllElements('RegimeFiscale').single.innerText;

void main() {
  test('an invoice that froze art. 86 prints its note, whatever the business answers today', () {
    expect(_printed(_invoice(_chosen)), _art86);
    expect(_printed(_invoice(_chosen, credit: true)), _art86);
  });

  test('an invoice of the ordinary regime, and one that froze nothing, print what they always did', () {
    expect(_printed(_invoice(_ordinary), today: 'associations'), _ordinaryNote);
    expect(_printed(_invoice(null), today: 'associations'), _ordinaryNote);
  });

  test('the preview of a month says what the invoice will say: the regime chosen today, and none for a seller with VAT', () {
    // nothing is issued yet: no number and nothing frozen
    String preview(String choice, [String regime = 'exempt']) => '${invoiceReportData(
      const ReportStrings(),
      _invoice(null, regime: regime).copyWith(number: '', sellerParty: null),
      reference: ActiveTaxReference.current,
      workspace: _business(choice).copyWith(vatRegime: regime),
      proforma: true,
      copy: false,
    )['exemption_reason']}'.split('\n').first;
    expect(preview('associations'), _art86);
    expect(preview(''), _ordinaryNote);
    expect(preview('associations', 'vat_registered'), isNot(contains('art. 86')));
  });

  test('an offer names the regime chosen today', () {
    final note = legalMentionData(const ReportStrings(), _business('associations'), reference: ActiveTaxReference.current);
    expect(note['exemption_reason'], _art86);
  });

  test('a letter without an invoice names the regime chosen today', () {
    String note(String choice) => '${letterMentionData(
      const ReportStrings(),
      _business(choice),
      reference: ActiveTaxReference.current,
      on: DateTime(2027, 2),
    )['exemption_reason']}';
    expect(note('associations'), _art86);
    expect(note(''), contains('117/2026'));
  });

  test('the file has the code of art. 86 from 11 January 2027, and that of the flat rate before', () {
    expect(_stated(_invoice(_chosen), '2027-01-10'), 'RF19');
    expect(_stated(_invoice(_chosen), '2027-01-11'), 'RF21');
    expect(_stated(_invoice(_chosen), ''), 'RF19', reason: 'a file that does not say its day is written as before');
    expect(_stated(_invoice(_chosen, credit: true), '2027-01-12'), 'RF21');
  });

  test('the ordinary flat rate, an invoice without frozen facts and a seller with VAT never have that code', () {
    expect(_stated(_invoice(_ordinary), '2027-02-01'), 'RF19');
    expect(_stated(_invoice(null), '2027-02-01'), 'RF19');
    expect(_stated(_invoice(_chosen, regime: 'vat_registered'), '2027-02-01', regime: 'vat_registered'), 'RF01');
  });

  test('the stored choice travels alone: absent it is not written, and every other answer stays', () {
    expect(const InvoiceLegal().toJson().containsKey('flat_rate_regime'), isFalse);
    expect(InvoiceLegal.fromJson(const {'flat_rate_regime': 'associations'}).toJson()['flat_rate_regime'], 'associations');
    expect(withFlatRateRegime(const {'legal_form': 'APS'}, 'associations'), {'legal_form': 'APS', 'flat_rate_regime': 'associations'});
    expect(withFlatRateRegime(const {'legal_form': 'APS', 'flat_rate_regime': 'associations'}, ''), {'legal_form': 'APS'});
  });

  group('the question', () {
    /// Shows the answers of a business in [country] that stands towards VAT as [regime], and keeps what is chosen.
    Future<void> show(WidgetTester tester, String country, VatRegime regime) async {
      var chosen = '';
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => VatAnswerFields(
                keyPrefix: 'test',
                value: regime,
                onChanged: (_) {},
                flatRate: chosen,
                onFlatRate: (value) => setState(() => chosen = value),
                country: country,
                reference: ActiveTaxReference.current,
              ),
            ),
          ),
        ),
      );
    }

    final question = find.byKey(const ValueKey('test-flat-rate'));
    final note = find.byKey(const ValueKey('test-legal-text'));

    testWidgets('starts at the ordinary regime, and art. 86 shows its note', (tester) async {
      await show(tester, 'IT', VatRegime.exempt);
      expect(
        find.byWidgetPredicate((w) => w is HelpDot && w.anchor == MoneyHelpAnchor.moneyVatFlatRate),
        findsOneWidget,
        reason: 'the symbol of the question opens the section about it',
      );
      expect(tester.widget<RadioGroup<String>>(question).groupValue, '');
      expect(tester.widget<Text>(note).data, isNot(contains('art. 86')));
      await tester.tap(find.byKey(const ValueKey('test-flat-rate-associations')));
      await tester.pump();
      expect(tester.widget<Text>(note).data, contains(_art86));
    });

    testWidgets('is asked in Italy without VAT only', (tester) async {
      await show(tester, 'IT', VatRegime.notSubject);
      expect(question, findsOneWidget);
      for (final (country, regime) in [('IT', VatRegime.vatRegistered), ('FR', VatRegime.exempt), ('DE', VatRegime.notSubject)]) {
        await tester.pumpWidget(const SizedBox());
        await show(tester, country, regime);
        expect(question, findsNothing, reason: '$country $regime');
      }
    });
  });
}
