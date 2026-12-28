// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2358 — one sample per e-invoice format, written where the
// `einvoice-validate` workflow runs the official validators on them
// (KoSIT with the XRechnung and Peppol BIS configurations, Mustang for
// Factur-X, the SdI and KSeF schemas). Without EINVOICE_SAMPLES_DIR the
// test only proves every sample builds and parses, so the suite stays
// offline; the validators run in CI, at pinned versions.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo/features/money/domain/invoice_pdf.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:xml/xml.dart';

import '../../helpers/building_abroad_documents.dart';
import '../../helpers/credit_note_without_vat_documents.dart';
import '../../helpers/deposit_einvoice_samples.dart';
import '../../helpers/einvoice_samples.dart';
import '../../helpers/goods_abroad_einvoice_samples.dart';
/// A VAT-registered French space invoicing a French company: 20 % on a
/// subscription and on two overage days, paid by transfer within 30 days.
Invoice _invoice() => Invoice(
  id: 'inv-1',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'F-2026-0042',
  issuedAt: DateTime(2026, 9, 30),
  period: '2026-09',
  title: '2026-09',
  lines: [
    const InvoiceLine(
      kind: 'subscription',
      label: '50',
      amountCents: 24000,
      vatPercent: 20,
      vatCategory: 'S',
    ),
    const InvoiceLine(
      kind: 'overage',
      label: '',
      quantity: 2,
      amountCents: 4800,
      vatPercent: 20,
      vatCategory: 'S',
    ),
    // #4436 -- a goods line that took two lots and a tagged piece: the structured invoice tells them as item attributes
    invoiceLineFromSnapshot(const {
      'kind': 'goods',
      'label': 'Honey',
      'quantity': 1,
      'amount_cents': 4800,
      'vat_percent': 20,
      'vat_category': 'S',
      'commercial': {
        'version': 1,
        'line_id': 'L-HONEY',
        'quantity': '4',
        'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
        'unit_price': {'amount': '10', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
        'supply': 'goods',
        'tax_facts': <String, Object?>{},
        'amounts': {'currency': 'EUR', 'net_minor': '4000', 'tax_minor': '800', 'gross_minor': '4800'},
      },
    }),
  ],
  vatTotals: const [
    InvoiceVatTotal(
      percent: 20,
      category: 'S',
      grossCents: 33600,
      netCents: 28000,
      vatCents: 5600,
    ),
  ],
  lineTracks: const {
    'L-HONEY': [
      LineTrack(kind: LineTrackKind.lot, code: 'EARLY', quantity: '3'),
      LineTrack(kind: LineTrackKind.lot, code: 'LATE', quantity: '1'),
      LineTrack(kind: LineTrackKind.piece, code: 'SN-0001'),
    ],
  },
  totalCents: 33600,
  currency: 'EUR',
  memberName: 'Atelier Nord SARL',
  memberAddress: '1 Rue Test\n34120 Pézenas',
  workspaceName: 'Test Space',
  workspaceAddress: '2 Place du Marché',
  issuerName: 'Flo',
  signature: 'f' * 64,
  // #2358 — the French payment mentions (BR-FR-05), as frozen.
  legalSnapshot: const {
    'schema': 1,
    'seller_country': 'FR',
    'buyer_country': 'FR',
    'clauses': {
      'late_penalty': 'Pénalités de retard : trois fois le taux légal.',
      'recovery_indemnity':
          'Indemnité forfaitaire pour frais de recouvrement : 40 €.',
      'escompte': 'Pas d’escompte pour paiement anticipé.',
    },
  },
);

const _seller = InvoiceParty(
  name: 'Test Space SAS',
  street: '2 Place du Marché',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
  vatId: 'FR32812345678',
  legalId: '812345678',
  vatRegime: 'vat_registered',
  endpointId: '812345678',
  endpointScheme: '0225',
  email: 'billing@test-space.example',
  phone: '+33 4 00 00 00 00',
);

const _buyer = InvoiceParty(
  name: 'Atelier Nord SARL',
  street: '1 Rue Test',
  city: 'Pézenas',
  postalCode: '34120',
  country: 'FR',
  vatId: 'FR40303265045',
  legalId: '303265045',
  endpointId: '303265045',
  endpointScheme: '0225',
  email: 'compta@atelier-nord.example',
);

/// The same month billed once at a single national rate: [gross] at
/// [percent] %, split as the server would freeze it.
Invoice _nationalInvoice({
  required String currency,
  required double percent,
  required int gross,
  required int net,
}) => _invoice().copyWith(
  currency: currency,
  lines: [
    InvoiceLine(
      kind: 'subscription',
      label: '50',
      amountCents: gross,
      vatPercent: percent,
      vatCategory: 'S',
    ),
  ],
  vatTotals: [
    InvoiceVatTotal(
      percent: percent,
      category: 'S',
      grossCents: gross,
      netCents: net,
      vatCents: gross - net,
    ),
  ],
  totalCents: gross,
);

const _sellerIt = InvoiceParty(
  name: 'Spazio Prova S.r.l.',
  street: 'Via Roma 1',
  city: 'Milano',
  postalCode: '20121',
  country: 'IT',
  subdivision: 'MI',
  vatId: 'IT01234567897',
  legalId: '01234567897',
  vatRegime: 'vat_registered',
);

const _buyerIt = InvoiceParty(
  name: 'Studio Nord S.r.l.',
  street: 'Corso Italia 10',
  city: 'Torino',
  postalCode: '10121',
  country: 'IT',
  subdivision: 'TO',
  vatId: 'IT09876543217',
  endpointId: 'KRRH6B9',
);

const _sellerPl = InvoiceParty(
  name: 'Przestrzen Testowa Sp. z o.o.',
  street: 'ul. Prosta 1',
  city: 'Warszawa',
  postalCode: '00-850',
  country: 'PL',
  vatId: 'PL5260001246',
  vatRegime: 'vat_registered',
);

const _buyerPl = InvoiceParty(
  name: 'Pracownia Polnoc Sp. z o.o.',
  street: 'ul. Dluga 5',
  city: 'Krakow',
  postalCode: '31-147',
  country: 'PL',
  vatId: 'PL6750001923',
);

/// Belgium: both parties addressed by their enterprise number on Peppol.
const _sellerBe = InvoiceParty(
  name: 'Test Space BV',
  street: 'Rue de la Loi 1',
  city: 'Bruxelles',
  postalCode: '1000',
  country: 'BE',
  vatId: 'BE0123456749',
  legalId: '0123456749',
  vatRegime: 'vat_registered',
  endpointId: '0123456749',
  endpointScheme: '0208',
  email: 'billing@test-space.example',
);

const _buyerBe = InvoiceParty(
  name: 'Client NV',
  street: 'Boulevard du Roi Albert II 27',
  city: 'Bruxelles',
  postalCode: '1030',
  country: 'BE',
  vatId: 'BE0202239951',
  legalId: '0202239951',
  endpointId: '0202239951',
  endpointScheme: '0208',
  reference: 'PO-778',
);

/// Germany: a public buyer, addressed — and referenced — by its
/// Leitweg-ID, as XRechnung demands.
const _sellerDe = InvoiceParty(
  name: 'Test Space GmbH',
  street: 'Hauptstraße 1',
  city: 'Berlin',
  postalCode: '10115',
  country: 'DE',
  vatId: 'DE123456789',
  legalId: 'HRB 12345',
  vatRegime: 'vat_registered',
  endpointId: 'billing@test-space.example',
  endpointScheme: 'EM',
  email: 'billing@test-space.example',
  phone: '+49 30 000000',
);

const _buyerDe = InvoiceParty(
  name: 'Bezirksamt Mitte',
  street: 'Karl-Marx-Allee 31',
  city: 'Berlin',
  postalCode: '10178',
  country: 'DE',
  endpointId: '04011000-12345-34',
  endpointScheme: leitwegIdScheme,
  reference: '04011000-12345-34',
);

/// Romania: each address names its county.
const _sellerRo = InvoiceParty(
  name: 'Test Space SRL',
  street: 'Strada Exemplu 1',
  city: 'SECTOR1',
  postalCode: '010011',
  country: 'RO',
  subdivision: 'RO-B',
  vatId: 'RO1234567',
  legalId: 'J40/1234/2020',
  vatRegime: 'vat_registered',
);

const _buyerRo = InvoiceParty(
  name: 'Client SRL',
  street: 'Strada Client 2',
  city: 'Cluj-Napoca',
  postalCode: '400001',
  country: 'RO',
  subdivision: 'RO-CJ',
  vatId: 'RO7654321',
  legalId: '7654321',
);

String _line(InvoiceLine line) => invoiceLineText(const ReportStrings(), line);

pw.Font _ttf(String path) =>
    pw.Font.ttf(ByteData.sublistView(File(path).readAsBytesSync()));

const _pdfStrings = InvoicePdfStrings(
  invoiceTitle: 'Invoice',
  issuedOn: 'Issued on',
  issuedBy: 'Issued by',
  billedTo: 'Billed to',
  total: 'Balance due',
  signature: 'Digital signature (SHA-256)',
  voided: 'ERRONEOUS',
  voidedWatermark: 'Erroneous',
  proforma: 'Proforma',
  replaces: 'Replaces',
  description: 'Description',
  charges: 'Charges',
  payments: 'Payments',
  annex: 'Annex — details',
  attendance: 'Check-ins',
  activity: 'Bookings & payments',
  reserved: 'reserved',
  page: 'Page',
);

/// How a sample's order agreed to pay: the word the server writes, by the name its files carry.
const _paidBy = {'card': 'card', 'cash': 'cash', 'wallet': 'paypal'};

/// The formats that state the payment means: a sample of each per method.
const _paidFormats = ['en16931-ubl', 'en16931-cii', 'peppol-bis', 'xrechnung', 'cius-ro'];

/// The national formats, each with the methods it has a statement of its own for: SdI's list holds no online wallet.
const _paidNationally = {
  'fatturapa': ['card', 'cash'],
  'ksef-fa3': ['card', 'cash', 'wallet'],
};

/// The samples that state a payment method, validated beside the format ones.
final _paidSamples = {
  for (final format in _paidFormats)
    for (final name in _paidBy.keys) '$format-$name.xml',
  for (final MapEntry(key: format, value: names) in _paidNationally.entries)
    for (final name in names) '$format-$name.xml',
};

/// The invoice of an Italian association under art. 86, by file: the day it is made on. The schema of 11 January 2027 is the
/// first that knows the code of its regime.
const _associationSamples = {
  'fatturapa-associations-before.xml': '2027-01-10',
  'fatturapa-associations.xml': '2027-01-11',
};

/// The electronic invoice of a business under art. 86 when it is made on [day].
String _associationSample(String day) => buildChannelEInvoiceXml(
  EInvoiceFormat.fatturaPa,
  EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: _nationalInvoice(currency: 'EUR', percent: 0, gross: 24400, net: 24400).copyWith(
      lines: const [InvoiceLine(kind: 'subscription', label: '50', amountCents: 24400, vatCategory: 'E')],
      vatTotals: const [InvoiceVatTotal(percent: 0, category: 'E', grossCents: 24400, netCents: 24400, vatCents: 0)],
      legalSnapshot: const {'schema': 1, 'seller_country': 'IT', 'vat_exigibility': 'invoice', 'flat_rate_regime': 'associations'},
    ),
    seller: _sellerIt.copyWith(name: 'Circolo Prova APS', vatRegime: 'exempt'),
    buyer: _buyerIt,
    lineText: _line,
    iban: 'IT60X0542811101000000123456',
    dueDate: DateTime(2027, 1, 30),
    reference: ActiveTaxReference.current,
  ),
  madeOn: day,
);

/// #4162 — the measured-line samples, validated beside the format ones.
final _measuredSamples = {
  for (final name in ['deposit', 'deposit-final', 'deposit-credit-note', 'deposit-credit-note-zero', 'deposit-rate-change', 'deposit-rate-change-credit-note', 'deposit-new-rate-whole', 'deposit-received-before']) ...['en16931-ubl-$name.xml', 'en16931-cii-$name.xml'],
  'xrechnung-deposit-new-rate-whole.xml',
  'xrechnung-deposit-received-before.xml',
  'en16931-ubl-measured.xml',
  'en16931-cii-measured.xml',
  'en16931-ubl-credit-note.xml',
  'en16931-cii-credit-note.xml',
  'fatturapa-when-paid.xml',
  'fatturapa-measured.xml',
  'ksef-fa3-measured.xml',
  'fatturapa-credit-note.xml',
  'en16931-cii-gross.xml',
  'en16931-ubl-gross.xml',
  'fatturapa-gross.xml',
  'ksef-fa3-credit-note.xml',
};

/// The national samples with work on buildings abroad, by file: the seller's country and that of the customer, one at home, one in the
/// Union and one outside it. Each holds a line that follows the customer beside a building in the Union and one outside.
final _abroadSamples = {
  for (final buyer in ['home', 'eu', 'world'])
    for (final format in ['fatturapa', 'ksef-fa3']) '$format-abroad-$buyer.xml': (format: format, buyer: buyer),
};

/// The sample of [_abroadSamples] in [format] for the customer [buyer].
String _abroadSample({required String format, required String buyer}) {
  final seller = format == 'fatturapa' ? 'IT' : 'PL';
  final country = switch (buyer) { 'home' => seller, 'eu' => 'DE', _ => 'US' };
  final invoice = abroadInvoice(seller, country, [
    abroadLine(4000, category: buyer == 'world' ? 'G' : 'AE'),
    abroadLine(10000, place: 'FR'),
    abroadLine(6000, category: 'G', place: 'CH'),
  ]);
  return buildChannelEInvoiceXml(
    format == 'fatturapa' ? EInvoiceFormat.fatturaPa : EInvoiceFormat.ksefFa3,
    EInvoiceInput(
      paymentReferenceRules: installedPaymentReferenceRules,
      nationalRules: installedNationalInvoiceRules,
      invoice: invoice,
      seller: invoice.sellerParty!.copyWith(subdivision: seller == 'IT' ? 'MI' : ''),
      buyer: invoice.buyerParty!,
      lineText: _line,
      reference: ActiveTaxReference.current,
    ),
  );
}

/// The Factur-X credit note, validated beside the invoice.
const _facturXCreditNote = 'factur-x-credit-note.pdf';

/// The Factur-X credit note of a French business that charges no VAT.
const _facturXNoVatCredit = 'factur-x-no-vat-credit.pdf';

/// The one element of each syntax that states the VAT total of the document.
final _vatTotal = RegExp(
  r'(<cac:TaxTotal>\s*<cbc:TaxAmount[^>]*>|<ram:TaxTotalAmount[^>]*>)([0-9.]+)',
);

/// [xml] with one unit more VAT in its total than in its breakdown.
String _wrongVatTotal(String xml) {
  expect(_vatTotal.hasMatch(xml), isTrue, reason: 'the document states a VAT total');
  return xml.replaceFirstMapped(
    _vatTotal,
    (m) => '${m[1]}${(double.parse(m[2]!) + 1).toStringAsFixed(2)}',
  );
}

/// [xml] without its first [element].
String _without(String xml, String element) {
  final whole = RegExp('<$element>[^<]*</$element>');
  expect(whole.hasMatch(xml), isTrue, reason: 'the document states $element');
  return xml.replaceFirst(whole, '');
}

/// format id → file name and bytes.
Future<Map<String, Uint8List>> _samples() async {
  final invoice = _invoice();
  final ubl = buildInvoiceUbl(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: invoice,
    seller: _seller,
    buyer: _buyer,
    lineText: _line,
    iban: 'FR7630006000011234567890189', reference: ActiveTaxReference.current));
  final cii = buildInvoiceCii(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: invoice,
    seller: _seller,
    buyer: _buyer,
    lineText: _line,
    iban: 'FR7630006000011234567890189', reference: ActiveTaxReference.current));
  // #4162 — the same invoice with one measured line: 0.75 kg at 12.00 net,
  // 20 %: its exact quantity and unit code are what KoSIT validates.
  final measured = invoice.copyWith(
    lines: [
      invoiceLineFromSnapshot(<String, Object?>{
        'kind': 'service',
        'label': 'Beans',
        'quantity': 1,
        'amount_cents': 1080,
        'vat_percent': 20,
        'vat_category': 'S',
        'commercial': <String, Object?>{
          'version': 1,
          'line_id': 'L-1',
          'quantity': '0.75',
          'unit': <String, Object?>{
            'code': 'kg',
            'un_ece_code': 'KGM',
            'label': 'kg',
          },
          'unit_price': <String, Object?>{
            'amount': '12',
            'currency': 'EUR',
            'basis': 'net',
            'base_quantity': '1',
          },
          'supply': 'goods',
          'tax_facts': <String, Object?>{},
          'amounts': <String, Object?>{
            'currency': 'EUR',
            'net_minor': '900',
            'tax_minor': '180',
            'gross_minor': '1080',
          },
        },
      }),
    ],
    vatTotals: const [
      InvoiceVatTotal(
        percent: 20,
        category: 'S',
        grossCents: 1080,
        netCents: 900,
        vatCents: 180,
      ),
    ],
    totalCents: 1080,
  );
  // #4162 -- its credit note of 0.5 kg (6.00 net, 1.20 VAT), as the server
  // freezes it (1043): the line it credits cited, every amount credited.
  final creditNote = measured.copyWith(
    id: 'inv-credit',
    number: 'AV-2026-0001',
    creditOfInvoiceId: measured.id,
    lines: [
      invoiceLineFromSnapshot(<String, Object?>{
        'kind': 'service',
        'label': 'Beans',
        'quantity': 1,
        'amount_cents': -720,
        'vat_percent': 20,
        'vat_category': 'S',
        'commercial': <String, Object?>{
          'version': 1,
          'line_id': 'C-1',
          'credits_line_id': 'L-1',
          'quantity': '0.5',
          'unit': <String, Object?>{
            'code': 'kg',
            'un_ece_code': 'KGM',
            'label': 'kg',
          },
          'unit_price': <String, Object?>{
            'amount': '12',
            'currency': 'EUR',
            'basis': 'net',
            'base_quantity': '1',
          },
          'supply': 'goods',
          'tax_facts': <String, Object?>{},
          'amounts': <String, Object?>{
            'currency': 'EUR',
            'net_minor': '-600',
            'tax_minor': '-120',
            'gross_minor': '-720',
          },
        },
      }),
    ],
    vatTotals: const [
      InvoiceVatTotal(
        percent: 20,
        category: 'S',
        grossCents: -720,
        netCents: -600,
        vatCents: -120,
      ),
    ],
    totalCents: -720,
  );
  // the plain sample again, its order paid by the method the server calls [word]
  EInvoiceInput paidInput(String word) => EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: invoice.copyWith(paymentMethod: word),
    seller: _seller,
    buyer: _buyer,
    lineText: _line,
    iban: 'FR7630006000011234567890189',
    reference: ActiveTaxReference.current,
  );
  EInvoiceInput creditNoteInput() => EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: creditNote,
    seller: _seller,
    buyer: _buyer,
    lineText: _line,
    iban: 'FR7630006000011234567890189',
    reference: ActiveTaxReference.current,
    preceding: PrecedingInvoice.of(measured),
    creditedLineNote: const ReportStrings().creditedLine,
  );
  // the same French business as one that charges no VAT, giving 40.00 back
  final noVatCredit = creditNote.copyWith(
    lines: [abroadLine(-4000, category: 'E')],
    vatTotals: const [InvoiceVatTotal(percent: 0, category: 'E', grossCents: -4000, netCents: -4000, vatCents: 0)],
    totalCents: -4000,
  );
  final noVatCreditInput = EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: noVatCredit,
    seller: _seller.copyWith(vatRegime: 'exempt', taxExemptionReason: 'TVA non applicable, art. 293 B du CGI'),
    buyer: _buyer,
    lineText: _line,
    iban: 'FR7630006000011234567890189',
    reference: ActiveTaxReference.current,
    preceding: PrecedingInvoice.of(measured.copyWith(lines: [abroadLine(4000, category: 'E')])),
    creditedLineNote: const ReportStrings().creditedLine,
  );
  EInvoiceInput measuredInput() => EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: measured,
    seller: _seller,
    buyer: _buyer,
    lineText: _line,
    iban: 'FR7630006000011234567890189',
    reference: ActiveTaxReference.current,
  );
  Future<Uint8List> facturX(Invoice shown, String xml) => buildInvoicePdf(InvoicePdfRequest(invoice: shown,
    strings: _pdfStrings,
    money: (cents) => '${(cents / 100).toStringAsFixed(2)} EUR',
    lineText: _line,
    activityText: (entry) => '',
    dateLabel: 'Sep 30, 2026',
    facturXml: xml,
    colorProfile: File('assets/pdf/sRGB2014.icc').readAsBytesSync(),
    baseFont: _ttf('assets/fonts/Roboto-Regular.ttf'),
    boldFont: _ttf('assets/fonts/Roboto-Bold.ttf')));
  // each national sample, for an order paid by the method the server calls [word] ('' : none known)
  // [frozen]: what the invoice froze when it was issued
  String fatturaPa([String word = '', Map<String, Object?>? frozen]) => buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa, EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: _nationalInvoice(
      currency: 'EUR',
      percent: 22,
      gross: 24400,
      net: 20000,
    ).copyWith(paymentMethod: word, legalSnapshot: frozen),
    seller: _sellerIt,
    buyer: _buyerIt,
    lineText: _line,
    iban: 'IT60X0542811101000000123456',
    dueDate: DateTime(2026, 10, 30), reference: ActiveTaxReference.current));
  // [bare]: without due date and account, as an invoice settled at the counter
  String ksef({String word = '', bool bare = false}) => buildChannelEInvoiceXml(EInvoiceFormat.ksefFa3, EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: _nationalInvoice(
      currency: 'PLN',
      percent: 23,
      gross: 24600,
      net: 20000,
    ).copyWith(paymentMethod: word),
    seller: _sellerPl,
    buyer: _buyerPl,
    lineText: _line,
    iban: bare ? '' : 'PL61109010140000071219812874',
    dueDate: bare ? null : DateTime(2026, 10, 30), reference: ActiveTaxReference.current));
  // #4162 -- the national profiles with the measured line: 0.75 kg at 12.00
  // net (9.00); the schemas validate its decimal quantity, unit and price.
  Invoice measuredNational(String currency, double percent, int tax) =>
      _nationalInvoice(
        currency: currency,
        percent: percent,
        gross: 900 + tax,
        net: 900,
      ).copyWith(
        lines: [
          invoiceLineFromSnapshot(<String, Object?>{
            'kind': 'goods',
            'label': 'Beans',
            'amount_cents': 900 + tax,
            'vat_percent': percent,
            'vat_category': 'S',
            'commercial': <String, Object?>{
              'version': 1,
              'line_id': 'L-1',
              'quantity': '0.75',
              'unit': <String, Object?>{
                'code': 'kg',
                'un_ece_code': 'KGM',
                'label': 'kg',
              },
              'unit_price': <String, Object?>{
                'amount': '12',
                'currency': currency,
                'basis': 'net',
                'base_quantity': '1',
              },
              'supply': 'goods',
              'tax_facts': <String, Object?>{},
              'amounts': <String, Object?>{
                'currency': currency,
                'net_minor': '900',
                'tax_minor': '$tax',
                'gross_minor': '${900 + tax}',
              },
            },
          }),
        ],
      );
  // Its credit note of 0.5 kg (6.00 net), as the server freezes it (1043:316-318).
  Invoice creditOfNational(Invoice sold, double percent, int tax) => sold.copyWith(
    id: '${sold.id}-credit',
    number: 'NC-2026-0001',
    creditOfInvoiceId: sold.id,
    lines: [
      invoiceLineFromSnapshot(<String, Object?>{
        'kind': 'goods',
        'label': 'Beans',
        'amount_cents': -(600 + tax),
        'vat_percent': percent,
        'vat_category': 'S',
        'commercial': <String, Object?>{
          'version': 1,
          'line_id': 'C-1',
          'credits_line_id': 'L-1',
          'quantity': '0.5',
          'unit': <String, Object?>{'code': 'kg', 'un_ece_code': 'KGM', 'label': 'kg'},
          'unit_price': <String, Object?>{
            'amount': '12',
            'currency': sold.currency,
            'basis': 'net',
            'base_quantity': '1',
          },
          'supply': 'goods',
          'tax_facts': <String, Object?>{},
          'amounts': <String, Object?>{
            'currency': sold.currency,
            'net_minor': '-600',
            'tax_minor': '${-tax}',
            'gross_minor': '${-(600 + tax)}',
          },
        },
      }),
    ],
    vatTotals: [
      InvoiceVatTotal(
        percent: percent,
        category: 'S',
        grossCents: -(600 + tax),
        netCents: -600,
        vatCents: -tax,
      ),
    ],
    totalCents: -(600 + tax),
  );
  final soldIt = measuredNational('EUR', 22, 198);
  final soldPl = measuredNational('PLN', 23, 207);
  final fatturaPaCredit = buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa, EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules,
    invoice: creditOfNational(soldIt, 22, 132),
    seller: _sellerIt,
    buyer: _buyerIt,
    lineText: _line,
    reference: ActiveTaxReference.current,
    preceding: PrecedingInvoice.of(soldIt),
    creditedLineNote: const ReportStrings().creditedLine));
  final ksefCredit = buildChannelEInvoiceXml(EInvoiceFormat.ksefFa3, EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules,
    invoice: creditOfNational(soldPl, 23, 138),
    seller: _sellerPl,
    buyer: _buyerPl,
    lineText: _line,
    reference: ActiveTaxReference.current,
    preceding: PrecedingInvoice.of(soldPl),
    creditedLineNote: const ReportStrings().creditedLine));
  // #4162 -- a price entered GROSS, as 0996:297-301 freezes it: 3 h at 10.00
  // gross, 20 % (22 % for SdI): its net unit price needs three places (8.333).
  Invoice grossPriced(String currency, double percent, int net, int gross) =>
      _nationalInvoice(
        currency: currency,
        percent: percent,
        gross: gross,
        net: net,
      ).copyWith(
        lines: [
          invoiceLineFromSnapshot(<String, Object?>{
            'kind': 'service',
            'label': 'Desk hours',
            'amount_cents': gross,
            'vat_percent': percent,
            'vat_category': 'S',
            'commercial': <String, Object?>{
              'version': 1,
              'line_id': 'L-1',
              'quantity': '3',
              'unit': <String, Object?>{
                'code': 'hour',
                'un_ece_code': 'HUR',
                'label': 'h',
              },
              'unit_price': <String, Object?>{
                'amount': '10',
                'currency': currency,
                'basis': 'gross',
                'base_quantity': '1',
              },
              'supply': 'general',
              'tax_facts': <String, Object?>{},
              'amounts': <String, Object?>{
                'currency': currency,
                'net_minor': '$net',
                'tax_minor': '${gross - net}',
                'gross_minor': '$gross',
              },
            },
          }),
        ],
      );
  // 3 × 10.00 = 30.00 gross; net round(3000 / 1.2) = 2500, round(3000 / 1.22) = 2459.
  EInvoiceInput grossInput(Invoice invoice, InvoiceParty seller, InvoiceParty buyer, String iban) => EInvoiceInput(
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    invoice: invoice,
    seller: seller,
    buyer: buyer,
    lineText: _line,
    iban: iban,
    dueDate: DateTime(2026, 10, 30),
    reference: ActiveTaxReference.current,
  );
  final euGross = grossPriced('EUR', 20, 2500, 3000);
  final ciiGross = buildInvoiceCii(grossInput(euGross, _seller, _buyer, 'FR7630006000011234567890189'));
  final ublGross = buildInvoiceUbl(grossInput(euGross, _seller, _buyer, 'FR7630006000011234567890189'));
  final fatturaPaGross = buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa,
      grossInput(grossPriced('EUR', 22, 2459, 3000), _sellerIt, _buyerIt, 'IT60X0542811101000000123456'));
  final fatturaPaMeasured = buildChannelEInvoiceXml(EInvoiceFormat.fatturaPa, EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules,
    invoice: measuredNational('EUR', 22, 198),
    seller: _sellerIt,
    buyer: _buyerIt,
    lineText: _line,
    iban: 'IT60X0542811101000000123456',
    dueDate: DateTime(2026, 10, 30), reference: ActiveTaxReference.current));
  final ksefMeasured = buildChannelEInvoiceXml(EInvoiceFormat.ksefFa3, EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules,
    invoice: measuredNational('PLN', 23, 207),
    seller: _sellerPl,
    buyer: _buyerPl,
    lineText: _line,
    iban: 'PL61109010140000071219812874',
    dueDate: DateTime(2026, 10, 30), reference: ActiveTaxReference.current));
  String profiled(
    UblProfile profile,
    Invoice invoice,
    InvoiceParty seller,
    InvoiceParty buyer,
    String iban,
  ) => buildInvoiceUbl(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: invoice,
    seller: seller,
    buyer: buyer,
    lineText: _line,
    iban: iban,
    dueDate: DateTime(2026, 10, 30),
    paymentTerms: '30 days net', reference: ActiveTaxReference.current),
    profile: profile);
  // The French invoice as its serializer writes it for a buyer whose identifiers are unknown.
  final ciiWithoutBuyerId = buildInvoiceCii(EInvoiceInput(paymentReferenceRules: installedPaymentReferenceRules, nationalRules: installedNationalInvoiceRules, invoice: invoice,
    seller: _seller,
    buyer: const InvoiceParty(
      name: 'Atelier Nord SARL',
      street: '1 Rue Test',
      city: 'Pézenas',
      postalCode: '34120',
      country: 'FR',
      email: 'compta@atelier-nord.example',
    ),
    lineText: _line,
    iban: 'FR7630006000011234567890189', reference: ActiveTaxReference.current));
  final samples = <String, Uint8List>{
    'en16931-ubl.xml': utf8.encode(ubl),
    'en16931-ubl-measured.xml': utf8.encode(buildInvoiceUbl(measuredInput())),
    'en16931-cii-measured.xml': utf8.encode(buildInvoiceCii(measuredInput())),
    'en16931-ubl-credit-note.xml': utf8.encode(buildInvoiceUbl(creditNoteInput())),
    'en16931-cii-credit-note.xml': utf8.encode(buildInvoiceCii(creditNoteInput())),
    for (final MapEntry(key: name, value: input) in depositEinvoiceSamples(seller: _seller, buyer: _buyer).entries) ...{
      'en16931-ubl-$name.xml': utf8.encode(buildInvoiceUbl(input)),
      'en16931-cii-$name.xml': utf8.encode(buildInvoiceCii(input)),
    },
    // a German final invoice after a change of the rate: the group of the old rate is below zero
    'xrechnung-deposit-new-rate-whole.xml': utf8.encode(
      buildInvoiceUbl(
        depositEinvoiceSamples(seller: _sellerDe, buyer: _buyerDe)['deposit-new-rate-whole']!,
        profile: UblProfile.xrechnung,
      ),
    ),
    'xrechnung-deposit-received-before.xml': utf8.encode(
      buildInvoiceUbl(
        depositEinvoiceSamples(seller: _sellerDe, buyer: _buyerDe)['deposit-received-before']!,
        profile: UblProfile.xrechnung,
      ),
    ),
    'peppol-bis.xml': utf8.encode(
      profiled(
        UblProfile.peppolBis,
        _nationalInvoice(
          currency: 'EUR',
          percent: 21,
          gross: 24200,
          net: 20000,
        ),
        _sellerBe,
        _buyerBe,
        'BE68539007547034',
      ),
    ),
    'xrechnung.xml': utf8.encode(
      profiled(
        UblProfile.xrechnung,
        _nationalInvoice(
          currency: 'EUR',
          percent: 19,
          gross: 23800,
          net: 20000,
        ),
        _sellerDe,
        _buyerDe,
        'DE02120300000000202051',
      ),
    ),
    'cius-ro.xml': utf8.encode(
      profiled(
        UblProfile.ciusRo,
        _nationalInvoice(
          currency: 'RON',
          percent: 19,
          gross: 23800,
          net: 20000,
        ),
        _sellerRo,
        _buyerRo,
        'RO49AAAA1B31007593840000',
      ),
    ),
    for (final MapEntry(key: name, value: word) in _paidBy.entries) ...{
      'en16931-ubl-$name.xml': utf8.encode(buildInvoiceUbl(paidInput(word))),
      'en16931-cii-$name.xml': utf8.encode(buildInvoiceCii(paidInput(word))),
      'peppol-bis-$name.xml': utf8.encode(profiled(
        UblProfile.peppolBis,
        _nationalInvoice(currency: 'EUR', percent: 21, gross: 24200, net: 20000).copyWith(paymentMethod: word),
        _sellerBe, _buyerBe, 'BE68539007547034')),
      'xrechnung-$name.xml': utf8.encode(profiled(
        UblProfile.xrechnung,
        _nationalInvoice(currency: 'EUR', percent: 19, gross: 23800, net: 20000).copyWith(paymentMethod: word),
        _sellerDe, _buyerDe, 'DE02120300000000202051')),
      'cius-ro-$name.xml': utf8.encode(profiled(
        UblProfile.ciusRo,
        _nationalInvoice(currency: 'RON', percent: 19, gross: 23800, net: 20000).copyWith(paymentMethod: word),
        _sellerRo, _buyerRo, 'RO49AAAA1B31007593840000')),
    },
    'fatturapa.xml': utf8.encode(fatturaPa()),
    'fatturapa-when-paid.xml': utf8.encode(fatturaPa('', const {'schema': 1, 'seller_country': 'IT', 'vat_exigibility': 'payment'})),
    for (final MapEntry(:key, :value) in _associationSamples.entries) key: utf8.encode(_associationSample(value)),
    'ksef-fa3.xml': utf8.encode(ksef()),
    for (final name in _paidNationally['fatturapa']!)
      'fatturapa-$name.xml': utf8.encode(fatturaPa(_paidBy[name]!)),
    for (final name in _paidNationally['ksef-fa3']!)
      'ksef-fa3-$name.xml': utf8.encode(ksef(word: _paidBy[name]!, bare: name == 'cash')),
    for (final MapEntry(:key, :value) in _abroadSamples.entries)
      key: utf8.encode(_abroadSample(format: value.format, buyer: value.buyer)),
    'fatturapa-measured.xml': utf8.encode(fatturaPaMeasured),
    'ksef-fa3-measured.xml': utf8.encode(ksefMeasured),
    'fatturapa-credit-note.xml': utf8.encode(fatturaPaCredit),
    'ksef-fa3-credit-note.xml': utf8.encode(ksefCredit),
    'en16931-cii-gross.xml': utf8.encode(ciiGross),
    'en16931-ubl-gross.xml': utf8.encode(ublGross),
    'fatturapa-gross.xml': utf8.encode(fatturaPaGross),
    'en16931-cii.xml': utf8.encode(cii),
    'factur-x.pdf': await facturX(invoice, cii),
    _facturXCreditNote: await facturX(creditNote, buildInvoiceCii(creditNoteInput())),
    for (final MapEntry(:key, :value) in creditNoteWithoutVatSamples().entries) key: utf8.encode(value),
    for (final MapEntry(:key, :value) in goodsAbroadSamples().entries) key: utf8.encode(value),
    _facturXNoVatCredit: await facturX(noVatCredit, buildInvoiceCii(noVatCreditInput)),
  };
  String xmlOf(String name) => utf8.decode(samples[name]!);
  return {
    ...samples,
    for (final name in ['en16931-ubl', 'en16931-cii', 'xrechnung', 'peppol-bis', 'cius-ro'])
      'refused-$name.xml': utf8.encode(_wrongVatTotal(xmlOf('$name.xml'))),
    'refused-factur-x.pdf': await facturX(invoice, _wrongVatTotal(cii)),
    refusedWithoutBuyerId: await facturX(invoice, ciiWithoutBuyerId),
    'refused-fatturapa.xml': utf8.encode(_without(xmlOf('fatturapa.xml'), 'Imposta')),
    'refused-ksef-fa3.xml': utf8.encode(_without(xmlOf('ksef-fa3.xml'), 'P_14_1')),
  };
}

void main() {
  test(
    'every e-invoice sample builds, and lands where CI validates it',
    () async {
      final samples = await _samples();
      for (final MapEntry(:key, :value) in samples.entries) {
        if (key.endsWith('.xml')) {
          expect(
            () => XmlDocument.parse(utf8.decode(value)),
            returnsNormally,
            reason: key,
          );
        }
      }
      expect(
        samples.keys.toSet(),
        {
          ...eInvoiceSampleFiles.values,
          ..._measuredSamples,
          ..._paidSamples,
          ..._abroadSamples.keys,
          ..._associationSamples.keys,
          _facturXCreditNote,
          ...creditNoteWithoutVatSamples().keys,
          ...goodsAbroadSamples().keys,
          _facturXNoVatCredit,
          ...refusedEInvoiceSamples.keys,
        },
        reason: 'one sample per format the app claims is validated, the '
            'measured line of #4162 and its credit note in both EN 16931 syntaxes '
            'and in the national profiles, and one per validator that must be refused',
      );
      final dir = Platform.environment['EINVOICE_SAMPLES_DIR'] ?? '';
      if (dir.isEmpty) return;
      Directory(dir).createSync(recursive: true);
      for (final MapEntry(:key, :value) in samples.entries) {
        File('$dir/$key').writeAsBytesSync(value);
      }
    },
  );
}
