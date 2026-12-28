// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The documents of a quote with a deposit, line for line as the server writes them: the deposit invoice, the final
// invoice that takes it off, and their credit notes.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

/// The amounts of one line: its VAT rate, net and tax in cents.
typedef DepositAmounts = ({num rate, int net, int tax});

/// The first example: 30 % of 3,114.00 net at 20 %.
const oneRateGoods = <DepositAmounts>[(rate: 20, net: 311400, tax: 62280)];
const oneRateDeposit = <DepositAmounts>[(rate: 20, net: 93420, tax: 18684)];

/// The second example: 30 % of 100.00 at 20 % and 100.00 at 5.5 %.
const twoRateGoods = <DepositAmounts>[(rate: 20, net: 10000, tax: 2000), (rate: 5.5, net: 10000, tax: 550)];
const twoRateDeposit = <DepositAmounts>[(rate: 20, net: 3000, tax: 600), (rate: 5.5, net: 3000, tax: 165)];

/// The id of the deposit invoice in every document here.
const depositInvoiceId = 'deposit-1';

/// The deposit part of a line that takes the deposit off.
const deductedPart = {'role': 'deducted', 'for': 'goods', 'invoice_id': depositInvoiceId};

/// The commercial facts of a line of [amounts]: a price VAT included, below zero where the amounts are.
Map<String, Object?> commercialJson(String id, DepositAmounts amounts, {Object? deposit, String credits = ''}) {
  final gross = amounts.net + amounts.tax;
  // a credit note keeps the price of the line it credits, so only its amounts change their sign
  final price = credits.isEmpty ? gross : -gross;
  return {
    'version': 1,
    'line_id': id,
    if (credits.isNotEmpty) 'credits_line_id': credits,
    'quantity': '1',
    'unit': {'code': 'piece', 'label': 'piece', 'un_ece_code': 'C62'},
    'unit_price': {'amount': (price / 100).toStringAsFixed(2), 'currency': 'EUR', 'basis': 'gross', 'base_quantity': '1'},
    'supply': 'goods',
    'tax_facts': const <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '${amounts.net}',
      'tax_minor': '${amounts.tax}',
      'gross_minor': '$gross',
      'rule': 'line_half_up',
    },
    'deposit': ?deposit,
  };
}

/// A printed line of [amounts] with its commercial facts.
InvoiceLine depositLine(String id, String label, DepositAmounts amounts, {Object? deposit, String credits = ''}) => InvoiceLine(
  kind: 'service',
  label: label,
  amountCents: amounts.net + amounts.tax,
  vatPercent: amounts.rate.toDouble(),
  vatCategory: amounts.rate == 0 ? 'Z' : 'S',
  commercial: commercialLineFromSnapshot(commercialJson(id, amounts, deposit: deposit, credits: credits)),
);

/// [amounts] with the opposite sign.
DepositAmounts negated(DepositAmounts amounts) => (rate: amounts.rate, net: -amounts.net, tax: -amounts.tax);

/// A document of [lines] with its totals per rate, as the server freezes them.
Invoice depositDocument(String id, String number, List<InvoiceLine> lines, {String? creditOf, String replaces = ''}) {
  final rates = {for (final line in lines) line.vatPercent}.toList();
  int sum(double rate, int Function(CommercialAmounts) of) => lines
      .where((line) => line.vatPercent == rate)
      .fold(0, (total, line) => total + of(line.exactFacts!.amounts));
  return Invoice(
    id: id,
    workspaceId: 'w1',
    memberId: 'm1',
    number: number,
    issuedAt: DateTime(2026, 12, id == depositInvoiceId ? 1 : 22),
    title: '2026-12-22',
    lines: lines,
    totalCents: lines.fold(0, (total, line) => total + line.amountCents),
    currency: 'EUR',
    memberName: 'Atelier Lumi',
    memberAddress: '1 rue du Port',
    workspaceName: 'Test Business',
    workspaceAddress: '4 avenue Test',
    issuerName: 'Test Issuer',
    signature: 'f',
    source: 'standalone',
    creditOfInvoiceId: creditOf,
    replacesNumber: replaces,
    vatTotals: [
      for (final rate in rates)
        InvoiceVatTotal(
          percent: rate,
          category: rate == 0 ? 'Z' : 'S',
          grossCents: sum(rate, (a) => a.grossMinor),
          netCents: sum(rate, (a) => a.netMinor),
          vatCents: sum(rate, (a) => a.taxMinor),
        ),
    ],
  );
}

/// The invoice that asks for [deposit], or, with [receivedOn] ('2026-11-27'), one made from money that came in that day.
Invoice depositInvoice(List<DepositAmounts> deposit, {String replaces = '', String? receivedOn}) =>
    depositDocument(depositInvoiceId, 'INV-2026-0001', replaces: replaces, [
      for (final (i, amounts) in deposit.indexed)
        depositLine('asked-$i', 'Deposit: quote QUO-2026-0001 (30 %)', amounts, deposit: {'role': 'asked', 'for': 'goods', 'received_on': ?receivedOn}),
    ]);

/// The final invoice of [goods] that takes [deposit] off.
Invoice finalInvoice(List<DepositAmounts> goods, List<DepositAmounts> deposit, {String replaces = ''}) =>
    depositDocument('final-1', 'INV-2026-0002', replaces: replaces, [
      for (final (i, amounts) in goods.indexed) depositLine('goods-$i', 'Oak table ${i + 1}', amounts),
      for (final (i, amounts) in deposit.indexed)
        depositLine('deducted-$i', 'Less deposit invoice no. INV-2026-0001', negated(amounts), deposit: deductedPart),
    ]);

/// The final invoice of 1,000.00 without VAT at 20 % after a deposit of 110.00 that was paid at 10 %: the 100.00 paid in advance
/// leave the rate of the day and stand at the rate they were paid with, then the deposit is taken off.
Invoice finalInvoiceAfterRateChange() {
  const part = (rate: 10, net: 10000, tax: 1000);
  Map<String, Object?> role(String word) => {...deductedPart, 'role': word};
  return depositDocument('final-1', 'INV-2026-0002', [
    depositLine('goods-0', 'Oak table', (rate: 20, net: 100000, tax: 20000)),
    depositLine('off-0', "Part paid in advance on 27/11/2026, at today's rate", (rate: 20, net: -10000, tax: -2000), deposit: role('rate_off')),
    depositLine('paid-0', 'Part paid in advance on 27/11/2026, at 10% VAT', part, deposit: role('rate_paid')),
    depositLine('deducted-0', 'Less deposit invoice no. INV-2026-0001', negated(part), deposit: deductedPart),
  ]);
}

/// The final invoice of 1,000.00 without VAT at 12 % after a deposit of 110.00 that was paid at 10 %, where the new rate applies to
/// the whole sale: no pair of lines, and the group of the old rate comes out below zero.
Invoice finalInvoiceAtNewRate() => depositDocument('final-1', 'INV-2026-0002', [
  depositLine('goods-0', 'Oak table', (rate: 12, net: 100000, tax: 12000)),
  depositLine('deducted-0', 'Less deposit invoice no. INV-2026-0001', negated((rate: 10, net: 10000, tax: 1000)), deposit: deductedPart),
]);

/// The credit note that gives [original] back whole, or only its lines [only].
Invoice creditNoteOf(Invoice original, {bool Function(InvoiceLine line)? only}) =>
    depositDocument('credit-1', 'AV-2026-0001', creditOf: original.id, [
      for (final line in original.lines)
        if (only == null || only(line))
          depositLine(
            'credit-${line.commercialLineId}',
            line.label,
            (
              rate: line.vatPercent,
              net: -line.exactFacts!.amounts.netMinor,
              tax: -line.exactFacts!.amounts.taxMinor,
            ),
            deposit: line.deposit?.raw,
            credits: line.commercialLineId!,
          ),
    ]);

/// The business that asks for the deposit.
const depositSeller = InvoiceParty(
  name: 'Test Business',
  street: '4 avenue Test',
  city: 'Testville',
  postalCode: '34120',
  country: 'FR',
  vatId: 'FR40303265045',
  legalId: '30326504500014',
  vatRegime: 'vat_registered',
);

/// The customer who pays it.
const depositBuyer = InvoiceParty(name: 'Atelier Lumi', street: '1 rue du Port', city: 'Testville', postalCode: '34120', country: 'FR');

/// What the electronic form of [invoice] is written from.
EInvoiceInput depositInput(Invoice invoice, {PrecedingInvoice? preceding, List<PrecedingInvoice> deposits = const []}) => EInvoiceInput(
  invoice: invoice,
  seller: depositSeller,
  buyer: depositBuyer,
  lineText: (line) => line.label,
  iban: 'FR76 3000 6000 0112 3456 7890 189',
  dueDate: DateTime(2026, 12, 31),
  paymentTerms: '30 days net',
  reference: const TaxReferenceSet([]),
  paymentReferenceRules: const PaymentReferenceRules(accountCountries: {}),
  nationalRules: const NationalInvoiceRules(
    domesticBuyerLegalIdCountries: {},
    exemptionReasonCodes: {},
    ciusNotesCountries: {},
    legalIdSchemes: {},
    reverseChargeWords: {},
  ),
  preceding: preceding,
  deposits: deposits,
  creditedLineNote: (line, number) => 'Credits line $line of invoice $number',
);
