// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — FatturaPA: the Italian invoice SdI accepts. The schema itself
// is checked in CI (einvoice_samples_test + the official XSD); these
// pin the Italian rules the schema cannot see — why a 0 % line carries
// no VAT (Natura), the stamp duty, the routing code, a credit note.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';
Invoice _invoice({
  int gross = 24400,
  double percent = 22,
  String category = 'S',
  String replacesNumber = '',
  String paymentMethod = '',
}) {
  final net = percent > 0
      ? vatSplit(gross.abs(), percent).netCents
      : gross.abs();
  final signedNet = gross < 0 ? -net : net;
  return Invoice(
    id: 'inv-1',
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: 'IT-2026/0042',
    issuedAt: DateTime(2026, 9, 30),
    period: '2026-09',
    title: '2026-09',
    lines: [
      InvoiceLine(
        kind: 'subscription',
        label: '50',
        amountCents: gross,
        vatPercent: percent,
        vatCategory: category,
      ),
    ],
    vatTotals: [
      InvoiceVatTotal(
        percent: percent,
        category: category,
        grossCents: gross,
        netCents: signedNet,
        vatCents: gross - signedNet,
      ),
    ],
    totalCents: gross,
    currency: 'EUR',
    memberName: 'Studio Nord',
    memberAddress: '',
    workspaceName: 'Spazio Prova',
    workspaceAddress: '',
    issuerName: 'Flo',
    signature: 'f' * 64,
    replacesNumber: replacesNumber,
    paymentMethod: paymentMethod,
  );
}

const _seller = InvoiceParty(
  name: 'Spazio Prova S.r.l.',
  street: 'Via Roma 1',
  city: 'Milano',
  postalCode: '20121',
  country: 'IT',
  subdivision: 'MI',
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

XmlDocument _doc({
  Invoice? invoice,
  InvoiceParty seller = _seller,
  InvoiceParty buyer = _buyer,
  String iban = '',
  DateTime? dueDate,
}) => XmlDocument.parse(
  buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa, EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: invoice ?? _invoice(),
    seller: seller,
    buyer: buyer,
    iban: iban,
    dueDate: dueDate,
    lineText: (line) => invoiceLineText(const ReportStrings(), line), reference: ActiveTaxReference.current)),
);

extension on XmlDocument {
  String one(String name) => findAllElements(name).first.innerText;
  Iterable<String> all(String name) =>
      findAllElements(name).map((e) => e.innerText);
}

/// What an invoice freezes whose VAT waits for the money.
const _whenPaid = {'schema': 1, 'seller_country': 'IT', 'vat_exigibility': 'payment'};

/// The code each method takes in ModalitaPagamento. The list has none for an online wallet, so a wallet stays the transfer
/// it was, like "other", a word of a newer server and no method at all.
const _paymentCodes = {
  'bank_transfer': 'MP05',
  'cash': 'MP01',
  'cheque': 'MP02',
  'card': 'MP08',
  'paypal': 'MP05',
  'twint': 'MP05',
  'wero': 'MP05',
  'lydia': 'MP05',
  'wise': 'MP05',
  'other': 'MP05',
  'a_word_of_a_newer_server': 'MP05',
  '': 'MP05',
};

const _iban = 'IT60 X054 2811 1010 0000 0123 456';

void main() {
  test('a private buyer gets FPR12, routed by its recipient code', () {
    final doc = _doc();
    expect(doc.rootElement.getAttribute('versione'), 'FPR12');
    expect(doc.one('FormatoTrasmissione'), 'FPR12');
    expect(doc.one('CodiceDestinatario'), 'KRRH6B9');
    expect(doc.all('PECDestinatario'), isEmpty);
    expect(doc.one('RegimeFiscale'), 'RF01');
    expect(doc.one('TipoDocumento'), 'TD01');
  });

  test('a taxed line states the net, the rate and the collectable tax', () {
    final doc = _doc();
    expect(doc.one('PrezzoTotale'), '200.00');
    expect(doc.one('AliquotaIVA'), '22.00');
    expect(doc.one('ImponibileImporto'), '200.00');
    expect(doc.one('Imposta'), '44.00');
    expect(doc.one('EsigibilitaIVA'), 'I');
    expect(doc.all('Natura'), isEmpty);
    expect(doc.one('ImportoTotaleDocumento'), '244.00');
  });

  test('a PEC mailbox routes as 0000000 plus the address', () {
    final doc = _doc(
      buyer: _buyer.copyWith(endpointId: 'acquisti@pec.example'),
    );
    expect(doc.one('CodiceDestinatario'), '0000000');
    expect(doc.one('PECDestinatario'), 'acquisti@pec.example');
  });

  test('a foreign buyer is routed as XXXXXXX', () {
    final doc = _doc(
      buyer: _buyer.copyWith(
        country: 'GB',
        postalCode: 'SW1A 1AA',
        vatId: 'GB980780684',
        endpointId: '',
      ),
    );
    expect(doc.one('CodiceDestinatario'), 'XXXXXXX');
    expect(
      doc.findAllElements('CAP').last.innerText,
      '00000',
      reason: 'a foreign postcode does not fit the five-digit CAP',
    );
  });

  test('a public buyer (six-character office code) gets FPA12', () {
    final doc = _doc(buyer: _buyer.copyWith(endpointId: 'UFY9MH'));
    expect(doc.rootElement.getAttribute('versione'), 'FPA12');
    expect(doc.one('CodiceDestinatario'), 'UFY9MH');
  });

  group('Natura — why a line carries no VAT', () {
    String natura(String category, {String buyerCountry = 'IT'}) => _doc(
      invoice: _invoice(percent: 0, category: category),
      buyer: _buyer.copyWith(country: buyerCountry),
    ).one('Natura');

    test('outside the scope → N2.2', () => expect(natura('O'), 'N2.2'));
    test('exempt → N4', () => expect(natura('E'), 'N4'));
    test('zero-rated → N3.5', () => expect(natura('Z'), 'N3.5'));
    test('intra-EU supply → N3.2', () => expect(natura('K'), 'N3.2'));
    test('a service outside the Union → N2.1', () => expect(natura('G'), 'N2.1'));
    test(
      'a reverse charge abroad → N2.1',
      () => expect(natura('AE', buyerCountry: 'DE'), 'N2.1'),
    );
    test(
      'a domestic reverse charge → N6.9',
      () => expect(natura('AE'), 'N6.9'),
    );
  });

  group('stamp duty', () {
    test('€2 on an exempt document above €77.47', () {
      final doc = _doc(
        invoice: _invoice(percent: 0, category: 'E', gross: 7748),
      );
      expect(doc.one('BolloVirtuale'), 'SI');
      expect(doc.one('ImportoBollo'), '2.00');
    });

    test('none at €77.47 or below', () {
      final doc = _doc(
        invoice: _invoice(percent: 0, category: 'E', gross: 7747),
      );
      expect(doc.all('DatiBollo'), isEmpty);
    });

    test('none on a taxed document', () {
      expect(_doc().all('DatiBollo'), isEmpty);
    });

    test('none on an intra-EU supply, whatever its amount', () {
      final doc = _doc(
        invoice: _invoice(percent: 0, category: 'K', gross: 50000),
      );
      expect(doc.all('DatiBollo'), isEmpty);
    });
  });

  test('a business that settles VAT when it is paid states RF17 and VAT that falls due later', () {
    final doc = _doc(invoice: _invoice().copyWith(legalSnapshot: _whenPaid));
    expect(doc.one('RegimeFiscale'), 'RF17');
    expect(doc.all('EsigibilitaIVA'), ['D']);
  });

  test('a business that settles VAT when it is paid names no day for a line without VAT', () {
    final doc = _doc(invoice: _invoice(percent: 0, category: 'AE').copyWith(legalSnapshot: _whenPaid));
    expect(doc.one('RegimeFiscale'), 'RF17');
    expect(doc.all('EsigibilitaIVA'), isEmpty);
  });

  test('a seller charging no VAT is on the flat-rate regime (RF19)', () {
    final doc = _doc(
      invoice: _invoice(percent: 0, category: 'O'),
      seller: _seller.copyWith(vatRegime: 'not_subject'),
    );
    expect(doc.one('RegimeFiscale'), 'RF19');
  });

  test('a credit note is TD04, its amounts stated as what is credited', () {
    final doc = _doc(
      invoice: _invoice(gross: -24400, replacesNumber: 'IT-2026/0041'),
    );
    expect(doc.one('TipoDocumento'), 'TD04');
    expect(doc.one('ImportoTotaleDocumento'), '244.00');
    expect(doc.one('PrezzoTotale'), '200.00');
    expect(doc.one('Imposta'), '44.00');
    expect(doc.one('IdDocumento'), 'IT-2026/0041');
    expect(
      doc.all('DatiPagamento'),
      isEmpty,
      reason: 'nothing is owed on a credit note',
    );
  });

  group('how the invoice is paid', () {
    for (final MapEntry(key: method, value: code) in _paymentCodes.entries) {
      test('"$method" is $code, the account for a transfer only, the due date always', () {
        final doc = _doc(
          invoice: _invoice(paymentMethod: method),
          iban: _iban,
          dueDate: DateTime(2026, 10, 30),
        );
        expect(doc.all('ModalitaPagamento'), [code]);
        expect(doc.all('IBAN'), [if (code == 'MP05') 'IT60X0542811101000000123456']);
        expect(doc.all('DataScadenzaPagamento'), ['2026-10-30']);
        expect(doc.all('ImportoPagamento'), ['244.00']);
      });
    }

    test('a method without a code of its own changes nothing in the document', () {
      final unsaid = _doc(iban: _iban).toXmlString();
      for (final MapEntry(key: method, value: code) in _paymentCodes.entries) {
        final said = _doc(invoice: _invoice(paymentMethod: method), iban: _iban).toXmlString();
        expect(said == unsaid, code == 'MP05', reason: method);
      }
    });

    test('a credit note states no payment, whatever the method', () {
      for (final method in _paymentCodes.keys) {
        final doc = _doc(
          invoice: _invoice(gross: -24400, replacesNumber: 'IT-2026/0041', paymentMethod: method),
          iban: _iban,
        );
        expect(doc.all('DatiPagamento'), isEmpty, reason: method);
      }
    });
  });

  test('ProgressivoInvio stays within ten basic-latin characters', () {
    final long = _invoice().copyWith(number: 'INVOICE-2026-000000042');
    final value = _doc(invoice: long).one('ProgressivoInvio');
    expect(value, matches(RegExp(r'^[A-Z0-9]{1,10}$')));
    expect(
      _doc(invoice: long).one('ProgressivoInvio'),
      value,
      reason: 'the same invoice always gets the same id',
    );
  });
}
