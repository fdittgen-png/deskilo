// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5850 -- a final invoice of 576.00 that takes off a deposit of 230.40 is a sale of 345.60 with 57.60 VAT: on the paper,
// in the file for the accountant, in the FEC, in DATEV, in Sage and in SAF-T. The deposit was received for its own
// invoice, so it is no money a second time. The same numbers with two deposits at two rates, and the months whose
// credits were read by their sign. The amounts stand here as numbers, so that the reading of the model is checked too.
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/audit_trail.dart';
import 'package:deskilo/features/money/domain/gobd_package.dart';
import 'package:deskilo/features/money/domain/gobd_tables.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../../helpers/made_up_books.dart';
import '../../helpers/made_up_documents.dart';

/// The invoice of the issue at the standard rate of [home]: 480.00 net, a deposit of [cents] taken off.
MadeUpDocument _one(MadeUpHome home, int cents, {MadeUpPayment payment = MadeUpPayment.open}) => MadeUpDocument(
  home: home,
  sale: MadeUpSale.zeroRated,
  lines: [Sold('1', '480.00', percent: home.rates.first), TakenOff(1, cents, percent: home.rates.first)],
  payment: payment,
);

/// The same with 100.00 net at the second rate beside it and a second deposit of [second] at that rate.
MadeUpDocument _two(MadeUpHome home, int first, int second) => MadeUpDocument(
  home: home,
  sale: MadeUpSale.zeroRated,
  lines: [
    Sold('1', '480.00', percent: home.rates.first),
    Sold('1', '100.00', percent: home.rates[1]),
    TakenOff(1, first, percent: home.rates.first),
    TakenOff(2, second, percent: home.rates[1]),
  ],
);

MadeUpDocument _month(List<MadeUpLine> lines) => MadeUpDocument(
  home: MadeUpHome.france,
  sale: MadeUpSale.zeroRated,
  lines: lines,
  payment: MadeUpPayment.paid,
);

/// What the FEC holds of [invoice]: the account and the amount of every line but those of its settlement.
List<(String, int)> _fec(MadeUpDocument d, Invoice invoice) => [
  for (final r in fecRowsOf(d, [invoice], const {})) (r.account, r.cents),
];

/// The two sides and the amount of every booking of [invoice].
List<(String, String, int)> _datev(MadeUpDocument d, Invoice invoice) => [
  for (final b in datevBookingsOf(d, [invoice], const {})) (b.debit, b.credit, b.cents),
];

/// Net, VAT, charges and payments as a template of a business prints them.
List<Object?> _paper(Invoice invoice) {
  final data = invoiceReportData(
    const ReportStrings(),
    invoice,
    reference: ActiveTaxReference.current,
    proforma: false,
    copy: false,
  );
  return [
    for (final field in const ['net_total', 'vat_total', 'charges', 'payments'])
      minorOf((data[field]! as String).replaceAll(RegExp(r'[^0-9.\-−]'), '').replaceAll('−', '-'), 2),
  ];
}

/// Net, VAT and gross of [invoice] in the file for the accountant.
List<int> _accountant(Invoice invoice) => [
  for (final column in const ['net', 'vat', 'gross'])
    minorOf(accountantRowsOf([invoice], const {})[invoice.number]![column]!, 2),
];

/// Gross, net and VAT of [invoice] in the table for the German tax audit.
List<Object?> _gobd(Invoice invoice) => gobdTables(
  GobdRequest(
    supplierName: 'Test Business',
    supplierLocation: 'Testville',
    dayOf: WorkspaceTime.dateOf,
    from: DateTime(2026),
    to: DateTime(2026, 12, 31),
    invoices: [invoice],
    matches: const {},
    currency: 'EUR',
  ),
).first.rows.single.sublist(8, 11);

int _audited(Invoice invoice) => buildAuditEvents(invoices: [invoice], matches: const {}, timezone: 'Europe/Berlin').single.amountCents;

void main() {
  final customers = madeUpFecAccounts.customers;
  final revenue = madeUpFecAccounts.revenue;
  final vat = madeUpFecAccounts.vat;

  group('a final invoice of 576.00 less a deposit of 230.40', () {
    final d = _one(MadeUpHome.france, 23040);
    final twice = _two(MadeUpHome.france, 23040, 5500);

    test('charges 345.60 in the model, and with two deposits at two rates 400.60', () {
      expect((d.invoice.netCents, d.invoice.vatCents, d.invoice.chargesCents), (28800, 5760, 34560));
      expect((twice.invoice.netCents, twice.invoice.vatCents, twice.invoice.chargesCents), (33800, 6260, 40060));
      expect(d.invoice.moneyIn, isEmpty);
      expect((d.invoice.takenOffCents, twice.invoice.takenOffCents), (0, 0));
    });

    test('the FEC balances and puts nothing on the bank account', () {
      expect(_fec(d, d.invoice), [(customers, 34560), (revenue, -28800), (vat, -5760)]);
      expect(_fec(twice, twice.invoice), [(customers, 40060), (revenue, -28800), (vat, -5760), (revenue, -5000), (vat, -500)]);
    });

    test('the bank holds the deposit once when both invoices are paid', () {
      final paid = _one(MadeUpHome.france, 23040, payment: MadeUpPayment.paid);
      int bank(Iterable<({String entry, String account, int cents})> rows) =>
          rows.where((r) => r.account == madeUpFecAccounts.bank).fold(0, (sum, r) => sum + r.cents);
      expect(bank(fecRowsOf(paid, paid.issued, paid.matches)), 57600);
    });

    test('DATEV has the sale at each rate less its deposit, and no money', () {
      // 480.00 net is 571.20 at 19 %, the deposit of 192.00 net is 228.48
      final german = _one(MadeUpHome.germany, 22848);
      final debtor = datevBookingsOf(german, [german.invoice], const {}).single.debit;
      expect(_datev(german, german.invoice), [(debtor, madeUpDatevAccounts.revenueAt(19), 34272)]);
      // 100.00 net is 107.00 at 7 %, the second deposit of 50.00 net is 53.50
      final both = _two(MadeUpHome.germany, 22848, 5350);
      expect(_datev(both, both.invoice), [
        (debtor, madeUpDatevAccounts.revenueAt(19), 34272),
        (debtor, madeUpDatevAccounts.revenueAt(7), 5350),
      ]);
    });

    test('DATEV has a sale at 19 % whose deposit was paid at 7 % on both accounts', () {
      // the part paid in advance stays at the rate it was paid with: it is taken out of 19 % and stated at 7 %
      final changed = MadeUpDocument(
        home: MadeUpHome.germany,
        sale: MadeUpSale.zeroRated,
        lines: const [
          Sold('1', '480.00', percent: 19),
          Sold('1', '200.00', percent: 7),
          TakenOff(1, 10700, percent: 7),
        ],
      );
      expect([for (final (_, account, cents) in _datev(changed, changed.invoice)) (account, cents)], [
        (madeUpDatevAccounts.revenueAt(19), 57120),
        (madeUpDatevAccounts.revenueAt(7), 10700),
      ]);
    });

    test('Sage has one SI for each rate, and no receipt', () {
      List<(String, int, int)> rows(MadeUpDocument d) => [
        for (final r in sageOf(d).rows)
          if (r.reference == d.invoice.number) (r.type, r.netMinor, r.taxMinor),
      ];
      expect(rows(_one(MadeUpHome.unitedKingdom, 23040)), [('SI', 28800, 5760)]);
      // 100.00 net is 105.00 at 5 %, the second deposit of 50.00 net is 52.50
      expect(rows(_two(MadeUpHome.unitedKingdom, 23040, 5250)), [('SI', 28800, 5760), ('SI', 5000, 250)]);
    });

    test('SAF-T has the deduction as a line of its own, the totals and an entry that balances', () {
      final file = safTOf(d, [d.invoice], const {});
      final stated = file.findAllElements('Invoice').single;
      expect([for (final line in stated.findElements('Line')) (amountOf(line, 'CreditAmount'), amountOf(line, 'DebitAmount'))], [(48000, 0), (0, 19200)]);
      expect([for (final name in const ['NetTotal', 'TaxPayable', 'GrossTotal']) amountOf(stated, name)], [28800, 5760, 34560]);
      int on(String account) => safTOn(account, safTLedgerLines(file));
      expect((on(madeUpSafTAccounts.customers), on(madeUpSafTAccounts.revenue), on(madeUpSafTAccounts.vat)), (34560, -28800, -5760));
      expect(on(madeUpSafTAccounts.bank), 0);
    });

    test('the paper, the file for the accountant, the audit trail and the German table say the same', () {
      expect(_paper(d.invoice), [28800, 5760, 34560, 0]);
      expect(_paper(twice.invoice), [33800, 6260, 40060, 0]);
      expect(_accountant(d.invoice), [28800, 5760, 34560]);
      expect(_accountant(twice.invoice), [33800, 6260, 40060]);
      expect(_gobd(d.invoice), [34560, 28800, 5760]);
      expect(_audited(d.invoice), 34560);
    });

    test('its credit note comes to zero with it, in the FEC, in DATEV, in Sage and in SAF-T', () {
      for (final d in [d, twice]) {
        final sums = sumsOf(fecRowsOf(d, [d.invoice, d.wholeCreditNote], const {}), (r) => r.account, (r) => r.cents);
        expect(sums.values.toSet(), {0}, reason: '$sums');
        expect(_fec(d, d.wholeCreditNote).first, (revenue, 28800));
      }
      for (final d in [_one(MadeUpHome.germany, 22848), _two(MadeUpHome.germany, 22848, 5350)]) {
        final bookings = datevBookingsOf(d, [d.invoice, d.wholeCreditNote], const {});
        for (final account in {for (final b in bookings) ...[b.debit, b.credit]}) {
          expect(datevOn(account, bookings), 0, reason: account);
        }
      }
      final file = safTOf(d, [d.invoice, d.wholeCreditNote], const {});
      for (final account in {for (final line in safTLedgerLines(file)) textOf(line, 'AccountID')}) {
        expect(safTOn(account, safTLedgerLines(file)), 0, reason: account);
      }
    });

    test('a credit note in part that gives the deduction back is a credit note in every file', () {
      final d = MadeUpDocument(
        home: MadeUpHome.france,
        sale: MadeUpSale.zeroRated,
        lines: const [Sold('2', '240.00', percent: 20), TakenOff(1, 23040, percent: 20)],
        // one table of 288.00 and the deposit of 230.40: 57.60 goes back
        givenBack: const {0: '1', 1: '1'},
      );
      final note = d.partCreditNote!;
      expect((note.netCents, note.vatCents, note.chargesCents), (-4800, -960, -5760));
      expect(_fec(d, note), [(revenue, 4800), (vat, 960), (customers, -5760)]);
      expect(_paper(note), [-4800, -960, -5760, 0]);
      expect(safTOf(d, [note], const {}).findAllElements('Invoice'), hasLength(1), reason: 'the export went through');
    });
  });

  group('a month', () {
    test('with a cancelled rental charges what is left of it', () {
      final d = _month(const [
        Charged('service', 6000, percent: 20),
        Charged('service', 2400, percent: 20),
        Credited(MadeUpCredit.cancelledRental, 2400, percent: 20),
      ]);
      expect((d.invoice.netCents, d.invoice.vatCents, d.invoice.chargesCents), (5000, 1000, 6000));
      expect(_fec(d, d.invoice), [(customers, 6000), (revenue, -5000), (vat, -1000)]);
      expect(_paper(d.invoice), [5000, 1000, 6000, 0]);
      expect(_accountant(d.invoice), [5000, 1000, 6000]);
      final cii = XmlDocument.parse(buildInvoiceCii(_input(d)));
      expect([
        for (final line in cii.findAllElements('ram:SpecifiedTradeSettlementLineMonetarySummation'))
          minorOf(line.innerText.trim(), 2),
      ], [5000, 2000, -2000]);
      expect(minorOf(cii.findAllElements('ram:GrandTotalAmount').single.innerText, 2), 6000);
    });

    test('with nothing but a payment is money on the bank account and no sale', () {
      final d = _month(const [Credited(MadeUpCredit.payment, 10000)]);
      expect(d.invoice.chargesCents, 0);
      expect(_fec(d, d.invoice), [(madeUpFecAccounts.bank, 10000), (customers, -10000)]);
      expect(_paper(d.invoice), [0, 0, 0, -10000]);
      expect(_accountant(d.invoice), [0, 0, 0]);
    });

    test('that owes the member charges what was used, and the payment stands beside it', () {
      final d = _month(const [Charged('service', 6000, percent: 20), Credited(MadeUpCredit.payment, 10000)]);
      expect(d.invoice.totalCents, -4000);
      expect(_accountant(d.invoice), [5000, 1000, 6000]);
      expect(_paper(d.invoice), [5000, 1000, 6000, -10000]);
      expect(_audited(d.invoice), 6000);
    });
  });

  test('a credit note prints what it gives back as charges below zero, not as payments', () {
    final d = MadeUpDocument(
      home: MadeUpHome.france,
      sale: MadeUpSale.zeroRated,
      lines: const [Sold('1', '50.00', percent: 20)],
    );
    expect(_paper(d.wholeCreditNote), [-5000, -1000, -6000, 0]);
    expect(_accountant(d.wholeCreditNote), [-5000, -1000, -6000]);
  });

  test('a credit note of the first documents, whose lines say nothing of what they are, gives back what it holds', () {
    final d = MadeUpDocument(home: MadeUpHome.france, sale: MadeUpSale.outOfScope, lines: const [Sold('1', '50.00', category: 'O')]);
    final old = d.wholeCreditNote.copyWith(
      lines: const [InvoiceLine(label: 'Desk', amountCents: -5000)],
      vatTotals: const [],
    );
    expect((old.chargesCents, old.netCents, old.takenOffCents), (-5000, -5000, 0));
    expect(_fec(d, old), [(revenue, 5000), (customers, -5000)]);
  });
}

EInvoiceInput _input(MadeUpDocument d) => EInvoiceInput(
  invoice: d.invoice,
  seller: d.seller,
  buyer: d.buyer,
  lineText: (line) => line.label,
  reference: ActiveTaxReference.current,
  paymentReferenceRules: installedPaymentReferenceRules,
  nationalRules: installedNationalInvoiceRules,
);
