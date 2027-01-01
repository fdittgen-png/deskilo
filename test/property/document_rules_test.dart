// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Rules that every document keeps, asked of 500 made-up ones each: on the paper, in the file for the accountant, in the FEC, in
// DATEV, in Sage, in SAF-T and in the electronic invoice. The money tests beside this one hold what somebody thought of; a fault between
// two chosen examples is found here on the day it is written.
//
// The seed is the same for everybody. The nightly run, which believes in another day (TESTS_DAY, scripts/tests_day.sh), takes that
// day as its seed. The seed stands in the name of every test, and MADE_UP_SEED=<seed> makes the same documents again.
//
// A rule that is broken today stands in [_known] with the number of its issue. That list only becomes shorter: an entry that
// breaks nothing any more turns its test red until it is taken out, in the change that repairs it.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/core/jurisdiction/installed_invoice_rules.dart';
import 'package:deskilo/core/jurisdiction/installed_payment_slips.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import '../features/money/support/datev_collective.dart';
import '../helpers/made_up_books.dart';
import '../helpers/made_up_documents.dart';

/// How many documents each rule is asked of.
const _count = 500;

/// The seed of a pull request and of everybody's machine.
const _fixedSeed = 20261231;

final int _seed = () {
  final environment = Platform.environment;
  if (int.tryParse(environment['MADE_UP_SEED'] ?? '') case final asked?) {
    return asked;
  }
  if ((environment['TESTS_DAY'] ?? '').isEmpty) return _fixedSeed;
  final day = const SystemClock().now().toUtc();
  return day.year * 10000 + day.month * 100 + day.day;
}();

/// What a rule says of a document: null where it holds, else what is wrong.
typedef _Rule = String? Function(MadeUpDocument document);

/// A rule that some documents break today.
typedef _Known = ({
  int issue,
  String what,
  bool Function(MadeUpDocument document) of,
});

const _euro = [MadeUpHome.france, MadeUpHome.portugal];

void main() {
  test('the maker makes every kind of document', () {
    final made = madeUpDocuments(
      _fixedSeed,
      count: _count,
      homes: MadeUpHome.values,
    );
    final lines = made.expand((d) => d.lines);
    final sold = lines.whereType<Sold>();
    int documents(bool Function(MadeUpDocument) of) => made.where(of).length;
    final found = {
      for (final home in MadeUpHome.values)
        '$home': documents((d) => d.home == home),
      for (final sale in MadeUpSale.values)
        '$sale': documents((d) => d.sale == sale),
      for (final payment in MadeUpPayment.values)
        '$payment': documents((d) => d.payment == payment),
      for (final credit in MadeUpCredit.values)
        '$credit': lines
            .whereType<Credited>()
            .where((l) => l.credit == credit)
            .length,
      for (final category in const ['S', 'Z', 'E', 'O', 'AE', 'G', 'K'])
        'category $category': sold.where((l) => l.category == category).length,
      for (final rates in const [1, 2, 3])
        '$rates rates': documents(
          (d) =>
              d.invoice.vatTotals.where((t) => t.percent > 0).length == rates,
        ),
      'eight lines': documents((d) => d.lines.length >= 8),
      'one line': documents((d) => d.lines.length == 1),
      'a broken quantity': sold.where((l) => l.quantity.contains('.')).length,
      'a price without VAT': sold.where((l) => !l.vatIncluded).length,
      'one deposit': documents((d) => d.deposits.length == 1),
      'two deposits': documents((d) => d.deposits.length == 2),
      'nothing left after the deposit': documents(
        (d) => d.takesDepositOff && d.invoice.totalCents == 0,
      ),
      'a credit note in part': documents((d) => d.partCreditNote != null),
      'a month that owes the member': documents(
        (d) => d.isMonth && d.invoice.totalCents < 0,
      ),
    };
    expect(
      found.entries.where((e) => e.value == 0).map((e) => e.key),
      isEmpty,
      reason: 'never made with seed $_fixedSeed',
    );
    for (final document in made) {
      for (final invoice in [
        ...document.issued,
        if (document.canBeCreditedWhole) document.wholeCreditNote,
      ]) {
        expect(
          invoice.lines.commercialFactsReadable,
          isTrue,
          reason: '${document.code}\n${invoice.lines}',
        );
      }
    }
  });

  test('a document that breaks a rule is made small and printed as code', () {
    final big = madeUpDocuments(
      _fixedSeed,
      count: 1,
      homes: _euro,
      where: (d) => d.takesDepositOff && d.lines.length > 5,
    ).single;
    final small = smallestOf(big, (d) => d.takesDepositOff);
    expect(small.lines.length, lessThan(big.lines.length));
    expect(
      small.smaller.where((d) => d.canBeIssued && d.takesDepositOff),
      isEmpty,
      reason: 'something more can be left out: ${small.code}',
    );
    expect(small.canBeIssued, isTrue);
    expect(
      small.code,
      allOf(
        contains('Sold('),
        contains('TakenOff('),
        contains('MadeUpDocument('),
      ),
    );
  });

  group('gross is net and VAT together', () {
    _holds('in the model', _modelAddsUp, homes: MadeUpHome.values);
    _holds('on the paper', _paperAddsUp, homes: MadeUpHome.values);
    _holds(
      'in the file for the accountant',
      _accountantFileAddsUp,
      homes: MadeUpHome.values,
    );
    _holds(
      'in Sage',
      _sageStates,
      homes: const [MadeUpHome.unitedKingdom],
      where: _sageTakes,
    );
    _holds('in a document of SAF-T', _safTGross, homes: _euro);
    _holds(
      'and a document of SAF-T has the lines for it',
      _safTHasItsLines,
      homes: _euro,
    );
  });

  group('every entry of the books balances', () {
    _holds('in the FEC', _fecBalances, homes: const [MadeUpHome.france]);
    _holds('in the ledger of SAF-T', _safTBalances, homes: _euro);
  });

  group('the entry of a document is the document', () {
    _holds('in the FEC', _fecIsTheDocument, homes: const [MadeUpHome.france]);
    _holds('in the ledger of SAF-T', _safTIsTheDocument, homes: _euro);
  });

  group('SAF-T says what a document is', () {
    _holds('a credit note', _safTNamesTheCreditNote, homes: _euro);
    _holds('why a line has no VAT', _safTSaysWhyNoVat, homes: _euro);
    _holds(
      'who made the program',
      _safTNamesItsMaker,
      homes: const [MadeUpHome.portugal],
    );
  });

  group('money on the bank account is money that was received', () {
    _holds('in the FEC', _fecBank, homes: const [MadeUpHome.france]);
    _holds(
      'in DATEV',
      _datevBank,
      homes: const [MadeUpHome.germany],
      where: _datevTakes,
    );
    _holds(
      'in Sage',
      _sageBank,
      homes: const [MadeUpHome.unitedKingdom],
      where: _sageTakes,
    );
    _holds('in the ledger of SAF-T', _safTBank, homes: _euro);
  });

  group('the bookings of DATEV are the document', () {
    _holds(
      'in their sum',
      _datevIsTheDocument,
      homes: const [MadeUpHome.germany],
      where: _datevTakes,
    );
    _holds(
      'and only what has VAT is on an account that adds it',
      _datevAddsNoVat,
      homes: const [MadeUpHome.germany],
      where: _datevTakes,
    );
  });

  group('the electronic invoice states the totals of the model', () {
    _holds(
      'in UBL',
      _ublStates,
      homes: MadeUpHome.values,
      where: _leavesAsEInvoice,
    );
    _holds(
      'in CII',
      _ciiStates,
      homes: MadeUpHome.values,
      where: _leavesAsEInvoice,
    );
  });

  group('a document and its whole credit note come to zero', () {
    bool credited(MadeUpDocument d) => d.canBeCreditedWhole;
    _holds(
      'in the model',
      _modelComesToZero,
      homes: MadeUpHome.values,
      where: credited,
    );
    _holds(
      'in the file for the accountant',
      _accountantFileComesToZero,
      homes: MadeUpHome.values,
      where: credited,
    );
    _holds(
      'in the FEC',
      _fecComesToZero,
      homes: const [MadeUpHome.france],
      where: credited,
    );
    _holds(
      'in DATEV',
      _datevComesToZero,
      homes: const [MadeUpHome.germany],
      where: (d) => credited(d) && _datevTakes(d),
    );
    _holds(
      'in the ledger of SAF-T',
      _safTLedgerComesToZero,
      homes: _euro,
      where: credited,
    );
    _holds(
      'in the documents of SAF-T',
      _safTDocumentsComeToZero,
      homes: _euro,
      where: credited,
    );
    _holds(
      'in UBL',
      _ublComesToZero,
      homes: MadeUpHome.values,
      where: (d) => credited(d) && _leavesAsEInvoice(d),
    );
    _holds(
      'in CII',
      _ciiComesToZero,
      homes: MadeUpHome.values,
      where: (d) => credited(d) && _leavesAsEInvoice(d),
    );
  });
}

final _netted = _asKnown(
  5853,
  'GrossTotal is without the money that a month took off',
  (d) => d.hasCredits,
);
final _creditNote = _asKnown(
  5853,
  'a credit note is an invoice (FT) without lines',
  (d) => d.partCreditNote != null,
);
final _wholeCreditNote = _asKnown(
  5853,
  'a credit note is without lines',
  (d) => true,
);
final _withoutVat = _asKnown(
  5853,
  'a line without VAT goes where the standard rate goes',
  (d) => d.hasLineWithoutVat,
);
final _withoutVatInSafT = _asKnown(
  5853,
  'every line without VAT has the code of the seller, whatever its reason',
  (d) => d.hasLineWithoutVat && d.sale.regime == 'vat_registered',
);
final _maker = _asKnown(
  5853,
  'the business is named as the maker of the program',
  (d) => true,
);

_Known _asKnown(int issue, String what, bool Function(MadeUpDocument) of) =>
    (issue: issue, what: what, of: of);

/// What is broken today, by the rule that finds it.
final _known = <_Rule, List<_Known>>{
  _datevAddsNoVat: [_withoutVat],
  _safTGross: [_netted],
  _safTHasItsLines: [_creditNote],
  _safTNamesTheCreditNote: [_creditNote],
  _safTSaysWhyNoVat: [_withoutVatInSafT],
  _safTNamesItsMaker: [_maker],
  _safTDocumentsComeToZero: [_wholeCreditNote],
};

final _made =
    <
      (List<MadeUpHome>, bool Function(MadeUpDocument)?),
      List<MadeUpDocument>
    >{};

/// The documents of [homes] that [where] takes, made once for all rules that ask for the same ones.
List<MadeUpDocument> _documents(
  List<MadeUpHome> homes,
  bool Function(MadeUpDocument)? where,
) => _made[(homes, where)] ??= madeUpDocuments(
  _seed,
  count: _count,
  homes: homes,
  where: where,
);

/// Asks [rule] of [_count] made-up documents of [homes].
void _holds(
  String name,
  _Rule rule, {
  required List<MadeUpHome> homes,
  bool Function(MadeUpDocument)? where,
}) {
  test('$name (seed $_seed)', () {
    String? broken(MadeUpDocument document) {
      try {
        return rule(document);
      } on TestFailure {
        rethrow;
      } on Object catch (error) {
        return 'it threw $error';
      }
    }

    final known = _known[rule] ?? const <_Known>[];
    final standing = <_Known>{};
    for (final (n, document) in _documents(homes, where).indexed) {
      if (broken(document) == null) continue;
      final reasons = known.where((k) => k.of(document)).toList();
      if (reasons.length == 1) standing.add(reasons.single);
      if (reasons.isNotEmpty) continue;
      final small = smallestOf(
        document,
        (d) =>
            (where?.call(d) ?? true) &&
            !known.any((k) => k.of(d)) &&
            broken(d) != null,
      );
      fail(
        '${broken(small)}\n\nDocument ${n + 1} of seed $_seed, with everything left out that is not needed for it:\n\n${small.code}\n\n'
        'MADE_UP_SEED=$_seed flutter test test/property/document_rules_test.dart makes it again.',
      );
    }
    // 500 other documents need not hold every rare one
    if (_seed != _fixedSeed) return;
    expect(
      [
        for (final k in known)
          if (!standing.contains(k)) '#${k.issue}: ${k.what}',
      ],
      isEmpty,
      reason: 'this breaks nothing any more: take it out of _known',
    );
  });
}

/// The first of [problems] that is not null.
String? _first(Iterable<String?> problems) => problems.nonNulls.firstOrNull;

/// Null where [stated] is [due].
String? _same(String what, Object? stated, Object? due) =>
    stated == due ? null : '$what is $stated and not $due';

// ── the model, the paper and the file for the accountant ──────────────────────────────────────────────────────────────

/// What [invoice] sells or gives back with its VAT, and the money it holds beside it, from its lines.
({int net, int tax, int gross, int money}) _of(Invoice invoice) {
  final (:supplies, :money) = invoice.statedLines;
  final gross = supplies.fold<int>(0, (sum, line) => sum + line.amountCents);
  final net = supplies.fold<int>(
    0,
    (sum, line) => sum + line.authoritativeNetCents,
  );
  return (
    net: net,
    tax: gross - net,
    gross: gross,
    money: money.fold<int>(0, (sum, line) => sum + line.amountCents),
  );
}

String? _modelAddsUp(MadeUpDocument document) => _first([
  for (final invoice in document.issued) ...[
    for (final total in invoice.vatTotals)
      _same(
        '${invoice.number}: the gross at ${total.percent} %',
        total.grossCents,
        total.netCents + total.vatCents,
      ),
    _same(
      '${invoice.number}: its total',
      invoice.totalCents,
      _of(invoice).gross + _of(invoice).money,
    ),
    _same('${invoice.number}: its VAT', invoice.vatCents, _of(invoice).tax),
    _same('${invoice.number}: its net', invoice.netCents, _of(invoice).net),
    if (invoice.creditOfInvoiceId == null)
      _same(
        '${invoice.number}: what it charges',
        invoice.chargesCents,
        _of(invoice).gross,
      ),
  ],
]);

String? _paperAddsUp(MadeUpDocument document) => _first([
  for (final invoice in document.issued)
    if (_of(invoice) case final due)
      if (documentMoneyFormat(invoice.currency, locale: null) case final money)
        if (invoiceReportData(
              const ReportStrings(),
              invoice,
              reference: ActiveTaxReference.current,
              proforma: false,
              copy: false,
            )
            case final paper) ...[
          _same(
            '${invoice.number}: the net on the paper',
            paper['net_total'],
            money.formatMinor(due.net),
          ),
          _same(
            '${invoice.number}: the VAT on the paper',
            paper['vat_total'],
            money.formatMinor(due.tax),
          ),
          _same(
            '${invoice.number}: the charges on the paper',
            paper['charges'],
            money.formatMinor(due.gross),
          ),
          _same(
            '${invoice.number}: the payments on the paper',
            paper['payments'],
            money.formatMinor(due.money),
          ),
        ],
]);

String? _accountantFileAddsUp(MadeUpDocument document) {
  final rows = accountantRowsOf(document.issued, document.matches);
  int minor(String text) => minorOf(text, document.home.digits);
  return _first([
    for (final invoice in document.issued)
      if (rows[invoice.number]! case final row) ...[
        _same(
          '${invoice.number}: the gross in the file',
          minor(row['gross']!),
          minor(row['net']!) + minor(row['vat']!),
        ),
        _same(
          '${invoice.number}: the net in the file',
          minor(row['net']!),
          _of(invoice).net,
        ),
        _same(
          '${invoice.number}: the VAT of its rates',
          [
            for (final MapEntry(:key, :value) in row.entries)
              if (key.startsWith('VAT ')) minor(value),
          ].fold<int>(0, (a, b) => a + b),
          minor(row['vat']!),
        ),
        if (jsonDecode(row['tax_components']!) case final List<Object?> parts)
          _same(
            '${invoice.number}: the net of its rates',
            parts.cast<Map<String, Object?>>().fold<int>(
              0,
              (sum, part) => sum + (part['base_cents']! as int),
            ),
            minor(row['net']!),
          ),
      ],
  ]);
}

String? _modelComesToZero(MadeUpDocument document) => _first([
  _same(
    'the total',
    document.invoice.totalCents + document.wholeCreditNote.totalCents,
    0,
  ),
  _same(
    'the net',
    document.invoice.netCents + document.wholeCreditNote.netCents,
    0,
  ),
  _same(
    'the VAT',
    document.invoice.vatCents + document.wholeCreditNote.vatCents,
    0,
  ),
]);

String? _accountantFileComesToZero(MadeUpDocument document) {
  final rows = accountantRowsOf([
    document.invoice,
    document.wholeCreditNote,
  ], const {}).values;
  return _first([
    for (final column in const ['net', 'vat', 'gross'])
      _same(
        'the $column',
        rows.fold<int>(
          0,
          (sum, row) => sum + minorOf(row[column]!, document.home.digits),
        ),
        0,
      ),
  ]);
}

// ── the FEC ───────────────────────────────────────────────────────────────────────────────────────────────────────────

String? _fecBalances(MadeUpDocument document) => _first([
  for (final MapEntry(key: entry, value: cents) in sumsOf(
    fecRowsOf(document, document.issued, document.matches),
    (r) => r.entry,
    (r) => r.cents,
  ).entries)
    _same('the difference of entry $entry', cents, 0),
]);

/// The customer owes the gross, the revenue is the net and the VAT is the VAT, each a debit above zero in the entry.
String? _isTheDocument(
  Invoice invoice, {
  required int customer,
  required int revenue,
  required int vat,
}) => _first([
  _same(
    '${invoice.number}: what the customer owes',
    customer,
    _of(invoice).gross,
  ),
  _same('${invoice.number}: its revenue', -revenue, _of(invoice).net),
  _same('${invoice.number}: its VAT', -vat, _of(invoice).tax),
]);

String? _fecIsTheDocument(MadeUpDocument document) {
  final rows = fecRowsOf(document, document.issued, document.matches);
  int on(Invoice invoice, bool Function(String account) of) => rows
      .where(
        (r) =>
            r.entry == '${madeUpFecAccounts.journals.sales.code}-${invoice.number}',
      )
      .where((r) => of(r.account))
      .fold<int>(0, (sum, r) => sum + r.cents);
  return _first([
    for (final invoice in document.issued)
      _isTheDocument(
        invoice,
        customer: on(invoice, (a) => a == madeUpFecAccounts.customers),
        revenue: on(invoice, (a) => a == madeUpFecAccounts.revenue),
        vat: on(invoice, (a) => a.startsWith('445')),
      ),
  ]);
}

String? _fecBank(MadeUpDocument document) => _same(
  'the money on the bank account',
  sumsOf(
        fecRowsOf(document, document.issued, document.matches),
        (r) => r.account,
        (r) => r.cents,
      )[madeUpFecAccounts.bank] ??
      0,
  document.received,
);

String? _fecComesToZero(MadeUpDocument document) => _first([
  for (final MapEntry(key: account, value: cents) in sumsOf(
    fecRowsOf(document, [document.invoice, document.wholeCreditNote], const {}),
    (r) => r.account,
    (r) => r.cents,
  ).entries)
    _same('what is left on account $account', cents, 0),
]);

// ── DATEV ─────────────────────────────────────────────────────────────────────────────────────────────────────────────

/// Whether every reason for no VAT is one that #5853 names an account for. A German chart has none for a sale that is zero-rated or
/// outside the scope of VAT, so an export that stops there is right.
bool _datevTakes(MadeUpDocument document) =>
    document.invoice.statedLines.supplies.every(
      (line) =>
          line.vatPercent > 0 || !const {'Z', 'O'}.contains(line.vatCategory),
    );

final _datevKept = Expando<List<DatevBooking>>();

/// The bookings of all that was issued.
List<DatevBooking> _datevOfIssued(MadeUpDocument document) =>
    _datevKept[document] ??= datevBookingsOf(
      document,
      document.issued,
      document.matches,
    );

/// The bookings that sell or take a sale back: no money and nothing given up.
Iterable<DatevBooking> _datevSales(Iterable<DatevBooking> bookings) =>
    bookings.where(
      (b) => ![
        madeUpDatevAccounts.bank,
        madeUpDatevAccounts.writeOff,
      ].any((account) => b.debit == account || b.credit == account),
    );

String? _datevBank(MadeUpDocument document) => _same(
  'the money on the bank account',
  datevOn(madeUpDatevAccounts.bank, _datevOfIssued(document)),
  document.received,
);

String? _datevIsTheDocument(MadeUpDocument document) {
  final sales = _datevSales(_datevOfIssued(document));
  return _first([
    for (final invoice in document.issued)
      _same(
        '${invoice.number}: what its bookings sell',
        datevOn(
          datevCollective.debtors['customer']!,
          sales.where((b) => b.documentRef == invoice.number),
        ),
        _of(invoice).gross,
      ),
  ]);
}

String? _datevAddsNoVat(MadeUpDocument document) {
  final sales = _datevSales(_datevOfIssued(document));
  return _first([
    for (final percent in document.home.rates)
      if (madeUpDatevAccounts.revenueAt(percent) case final account)
        for (final invoice in document.issued)
          _same(
            '${invoice.number}: what is on account $account, which adds $percent %,',
            -datevOn(
              account,
              sales.where((b) => b.documentRef == invoice.number),
            ),
            invoice.vatTotals
                .where((t) => t.percent == percent)
                .fold<int>(0, (sum, t) => sum + t.grossCents),
          ),
  ]);
}

String? _datevComesToZero(MadeUpDocument document) {
  final bookings = datevBookingsOf(document, [
    document.invoice,
    document.wholeCreditNote,
  ], const {});
  return _first([
    for (final account in {
      for (final b in bookings) ...[b.debit, b.credit],
    })
      _same('what is left on account $account', datevOn(account, bookings), 0),
  ]);
}

// ── Sage ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

/// Whether Sage has a code for every line: it has none for goods to another member state.
bool _sageTakes(MadeUpDocument document) => sageOf(document).blockers.isEmpty;

String? _sageStates(MadeUpDocument document) {
  final rows = sageOf(document).rows;
  int stated(Invoice invoice, int Function(SageRow) minor) => rows
      .where((r) => r.reference == invoice.number)
      .fold<int>(
        0,
        (sum, r) => switch (r.type) {
          'SI' => sum + minor(r),
          'SC' => sum - minor(r),
          _ => sum,
        },
      );
  return _first([
    for (final invoice in document.issued) ...[
      _same(
        '${invoice.number}: its net',
        stated(invoice, (r) => r.netMinor),
        _of(invoice).net,
      ),
      _same(
        '${invoice.number}: its VAT',
        stated(invoice, (r) => r.taxMinor),
        _of(invoice).tax,
      ),
    ],
  ]);
}

String? _sageBank(MadeUpDocument document) => _same(
  'the money on the bank account',
  sageOf(document).rows
      .where((r) => r.nominal == madeUpSageAccounts.bank)
      .fold<int>(0, (sum, r) => sum + (r.type == 'SP' ? -1 : 1) * r.netMinor),
  document.received,
);

// ── SAF-T ─────────────────────────────────────────────────────────────────────────────────────────────────────────────

final _safTKept = Expando<XmlDocument>();

/// The file over all that was issued.
XmlDocument _safTOfIssued(MadeUpDocument document) =>
    _safTKept[document] ??= safTOf(document, document.issued, document.matches);

String? _safTBalances(MadeUpDocument document) => _first([
  for (final entry in _safTOfIssued(document).findAllElements('Transaction'))
    _same(
      'the credit of entry ${textOf(entry, 'TransactionID')}',
      amountOf(entry, 'CreditAmount'),
      amountOf(entry, 'DebitAmount'),
    ),
]);

String? _safTIsTheDocument(MadeUpDocument document) {
  final entries = {
    for (final e in _safTOfIssued(document).findAllElements('Transaction'))
      textOf(e, 'TransactionID'): e,
  };
  int on(Invoice invoice, String account) => switch (entries[invoice.number]) {
    final entry? => safTOn(account, [
      ...entry.findAllElements('DebitLine'),
      ...entry.findAllElements('CreditLine'),
    ]),
    null => 0,
  };
  return _first([
    for (final invoice in document.issued)
      _isTheDocument(
        invoice,
        customer: on(invoice, madeUpSafTAccounts.customers),
        revenue: on(invoice, madeUpSafTAccounts.revenue),
        vat: on(invoice, madeUpSafTAccounts.vat),
      ),
  ]);
}

String? _safTBank(MadeUpDocument document) => _same(
  'the money on the bank account',
  safTOn(madeUpSafTAccounts.bank, safTLedgerLines(_safTOfIssued(document))),
  document.received,
);

/// What the lines of a document in the file come to, without VAT.
int _safTLines(XmlElement invoice) => invoice
    .findElements('Line')
    .fold<int>(
      0,
      (sum, line) =>
          sum + amountOf(line, 'CreditAmount') - amountOf(line, 'DebitAmount'),
    );

/// The first problem that [look] finds in a document of the SAF-T file.
String? _inSafT(
  MadeUpDocument document,
  String? Function(Invoice invoice, XmlElement stated) look,
) {
  final file = _safTOfIssued(document);
  final byNumber = {
    for (final e in file.findAllElements('Invoice')) textOf(e, 'InvoiceNo'): e,
  };
  return _first([
    for (final invoice in document.issued)
      look(invoice, byNumber[invoice.number]!),
  ]);
}

/// A credit note may state what it gives back above or below zero, as its kind says which it is.
String? _safTGross(MadeUpDocument document) =>
    _inSafT(document, (invoice, stated) {
      String? same(String what, String name, int due) => _same(
        '${invoice.number}: its $what',
        invoice.isCreditNote ? amountOf(stated, name).abs() : amountOf(stated, name),
        invoice.isCreditNote ? due.abs() : due,
      );
      return _first([
        same('net', 'NetTotal', _of(invoice).net),
        same('VAT', 'TaxPayable', _of(invoice).tax),
        same('gross', 'GrossTotal', _of(invoice).gross),
      ]);
    });

String? _safTHasItsLines(MadeUpDocument document) => _inSafT(
  document,
  (invoice, stated) => _same(
    '${invoice.number}: the sum of its lines',
    _safTLines(stated),
    _of(invoice).net,
  ),
);

String? _safTNamesTheCreditNote(MadeUpDocument document) => _inSafT(
  document,
  (invoice, stated) =>
      invoice.creditOfInvoiceId != null && textOf(stated, 'InvoiceType') == 'FT'
      ? '${invoice.number}: a credit note says that it is an invoice (FT)'
      : null,
);

/// What a line of the file says of its VAT: the code and, where it states one, the reason.
String _whyNoVat(XmlElement line) => [
  for (final name in const [
    'TaxCode',
    'TaxExemptionCode',
    'TaxExemptionReason',
  ])
    ...line.findAllElements(name).map((e) => e.innerText),
].join(' ');

Iterable<String> _saidWithoutVat(XmlElement stated) => [
  for (final line in stated.findAllElements('Line'))
    if (minorOf(textOf(line, 'TaxPercentage'), 2) == 0) _whyNoVat(line),
];

/// What the file of a business in [home] says of a line without VAT, by the category of the line. Zero-rated is left out: not
/// every country tells it from exempt.
final _safTReasons = {
  for (final home in _euro)
    home: {
      for (final sale in MadeUpSale.values)
        for (final category in sale.zeroCategories)
          if (category != 'Z')
            for (final said in _saidWithoutVat(
              _safTOfIssued(
                MadeUpDocument(
                  home: home,
                  sale: sale,
                  lines: [Sold('1', '10.00', category: category)],
                ),
              ).rootElement,
            ))
              (category, said),
    },
};

/// The reason of a line without VAT is its own: no line has the code of one with VAT, and none says what a line of another
/// category says.
String? _safTSaysWhyNoVat(MadeUpDocument document) => _inSafT(document, (
  invoice,
  stated,
) {
  final said = _saidWithoutVat(stated).toSet();
  final categories = {
    for (final line in invoice.statedLines.supplies)
      if (line.vatPercent == 0) line.vatCategory,
  };
  return _first([
    for (final why in said)
      if (why.startsWith('S'))
        '${invoice.number}: a line without VAT has the code of one with VAT',
    if (said.isNotEmpty && said.length < categories.length)
      '${invoice.number}: lines without VAT for different reasons say the same: $said',
    for (final (category, why) in _safTReasons[document.home]!)
      if (!categories.contains(category) &&
          !categories.contains('Z') &&
          said.contains(why))
        '${invoice.number}: a line of $categories says "$why", as one of $category does',
  ]);
});

String? _safTNamesItsMaker(MadeUpDocument document) {
  final file = _safTOfIssued(document);
  return textOf(file, 'ProductCompanyTaxID') == textOf(file, 'CompanyID')
      ? 'the business is named as the maker of the program'
      : null;
}

XmlDocument _safTOfBoth(MadeUpDocument document) =>
    safTOf(document, [document.invoice, document.wholeCreditNote], const {});

String? _safTLedgerComesToZero(MadeUpDocument document) {
  final lines = safTLedgerLines(_safTOfBoth(document));
  return _first([
    for (final account in {for (final line in lines) textOf(line, 'AccountID')})
      _same('what is left on account $account', safTOn(account, lines), 0),
  ]);
}

String? _safTDocumentsComeToZero(MadeUpDocument document) => _same(
  'the sum of the lines',
  _safTOfBoth(document)
      .findAllElements('Invoice')
      .fold<int>(0, (sum, e) => sum + _safTLines(e)),
  0,
);

// ── the electronic invoice ────────────────────────────────────────────────────────────────────────────────────────────

/// What an electronic invoice says of its amounts, below zero nowhere: a credit note states what it gives back.
typedef _Stated = ({
  bool givesBack,
  int lines,
  int net,
  int tax,
  int gross,
  int prepaid,
  int due,
  Map<String, (int net, int tax)> rates,
});

EInvoiceInput _input(MadeUpDocument document, Invoice invoice) {
  final archive = [...document.issued, document.invoice];
  return EInvoiceInput(
    invoice: invoice,
    seller: document.seller,
    buyer: document.buyer,
    lineText: (line) => line.label,
    dueDate: DateTime(2027, 1, 21),
    paymentTerms: '30 days net',
    reference: ActiveTaxReference.current,
    paymentReferenceRules: installedPaymentReferenceRules,
    nationalRules: installedNationalInvoiceRules,
    preceding: precedingInvoiceOf(invoice, archive),
    deposits: depositInvoicesOf(invoice, archive),
    creditedLineNote: (line, number) => 'Credits line $line of invoice $number',
  );
}

/// Whether the model lets [invoice] leave as an electronic one.
bool _ready(MadeUpDocument document, Invoice invoice) => checkEInvoiceReadiness(
  invoice: invoice,
  seller: document.seller,
  buyer: document.buyer,
  account: installedInvoiceAccount(),
  reference: ActiveTaxReference.current,
).ready;

bool _leavesAsEInvoice(MadeUpDocument document) =>
    _ready(document, document.invoice);

_Stated _ublTotals(MadeUpDocument document, Invoice invoice) {
  final file = XmlDocument.parse(buildInvoiceUbl(_input(document, invoice)))
      .rootElement;
  int minor(String text) => minorOf(text, document.home.digits);
  int amount(XmlElement of, String name) =>
      of.findElements(name).fold<int>(0, (sum, e) => sum + minor(e.innerText));
  final totals = file.findElements('cac:LegalMonetaryTotal').single;
  final tax = file.findElements('cac:TaxTotal').first;
  return (
    givesBack: _givesBack(
      file.name.local == 'CreditNote',
      textOf(
        file,
        file.name.local == 'CreditNote'
            ? 'cbc:CreditNoteTypeCode'
            : 'cbc:InvoiceTypeCode',
      ),
    ),
    lines:
        [
          ...file.findElements('cac:InvoiceLine'),
          ...file.findElements('cac:CreditNoteLine'),
        ].fold<int>(
          0,
          (sum, line) => sum + amount(line, 'cbc:LineExtensionAmount'),
        ),
    net: amount(totals, 'cbc:TaxExclusiveAmount'),
    tax: amount(tax, 'cbc:TaxAmount'),
    gross: amount(totals, 'cbc:TaxInclusiveAmount'),
    prepaid: amount(totals, 'cbc:PrepaidAmount'),
    due: amount(totals, 'cbc:PayableAmount'),
    rates: {
      for (final part in tax.findElements('cac:TaxSubtotal'))
        if (part.findElements('cac:TaxCategory').single case final category)
          _rate(
            textOf(category, 'cbc:ID'),
            category.findElements('cbc:Percent').firstOrNull?.innerText,
          ): (
            amount(part, 'cbc:TaxableAmount'),
            amount(part, 'cbc:TaxAmount'),
          ),
    },
  );
}

_Stated _ciiTotals(MadeUpDocument document, Invoice invoice) {
  final file = XmlDocument.parse(buildInvoiceCii(_input(document, invoice)))
      .rootElement;
  int minor(String text) => minorOf(text, document.home.digits);
  int amount(XmlElement of, String name) =>
      of.findElements(name).fold<int>(0, (sum, e) => sum + minor(e.innerText));
  final settlement = file
      .findAllElements('ram:ApplicableHeaderTradeSettlement')
      .single;
  final totals = settlement
      .findElements('ram:SpecifiedTradeSettlementHeaderMonetarySummation')
      .single;
  return (
    givesBack: _givesBack(
      null,
      textOf(
        file.findAllElements('rsm:ExchangedDocument').single,
        'ram:TypeCode',
      ),
    ),
    lines: file
        .findAllElements('ram:SpecifiedTradeSettlementLineMonetarySummation')
        .fold<int>(0, (sum, line) => sum + amount(line, 'ram:LineTotalAmount')),
    net: amount(totals, 'ram:TaxBasisTotalAmount'),
    tax: amount(totals, 'ram:TaxTotalAmount'),
    gross: amount(totals, 'ram:GrandTotalAmount'),
    prepaid: amount(totals, 'ram:TotalPrepaidAmount'),
    due: amount(totals, 'ram:DuePayableAmount'),
    rates: {
      for (final part in settlement.findElements('ram:ApplicableTradeTax'))
        _rate(
          textOf(part, 'ram:CategoryCode'),
          part.findElements('ram:RateApplicablePercent').firstOrNull?.innerText,
        ): (
          amount(part, 'ram:BasisAmount'),
          amount(part, 'ram:CalculatedAmount'),
        ),
    },
  );
}

/// Whether a file with this type code gives something back. The amounts of a credit note stand above zero, so its kind alone says
/// it; [named] is what the name of a UBL file says, which has to agree.
bool _givesBack(bool? named, String typeCode) {
  final givesBack = typeCode == '381';
  if (named != null && named != givesBack) {
    throw StateError('a file of the other kind has the type $typeCode');
  }
  return givesBack;
}

/// The name of a rate: its category and its percentage, which a line outside the scope of VAT does not state.
String _rate(String category, String? percent) =>
    '$category ${double.parse(percent ?? '0')}';

String? _ublStates(MadeUpDocument document) =>
    _eInvoiceStates(document, _ublTotals);

String? _ciiStates(MadeUpDocument document) =>
    _eInvoiceStates(document, _ciiTotals);

String? _ublComesToZero(MadeUpDocument document) =>
    _eInvoicesComeToZero(document, _ublTotals);

String? _ciiComesToZero(MadeUpDocument document) =>
    _eInvoicesComeToZero(document, _ciiTotals);

String? _eInvoiceStates(
  MadeUpDocument document,
  _Stated Function(MadeUpDocument, Invoice) totals,
) => _first([
  for (final invoice in document.issued)
    if (_ready(document, invoice))
      if ((stated: totals(document, invoice), due: _of(invoice)) case (
        :final stated,
        :final due,
      ))
        if (stated.givesBack ? -1 : 1 case final sign) ...[
          _same(
            '${invoice.number}: that it is a credit note',
            stated.givesBack,
            invoice.isCreditNote,
          ),
          _same(
            '${invoice.number}: the sum of its lines',
            stated.lines,
            sign * due.net,
          ),
          _same('${invoice.number}: its net', stated.net, sign * due.net),
          _same('${invoice.number}: its VAT', stated.tax, sign * due.tax),
          _same('${invoice.number}: its gross', stated.gross, sign * due.gross),
          _same(
            '${invoice.number}: what was paid before',
            stated.prepaid,
            -due.money,
          ),
          _same(
            '${invoice.number}: what is due',
            stated.due,
            sign * invoice.totalCents,
          ),
          // a document without a breakdown contradicts nothing
          if (invoice.vatTotals.isNotEmpty)
            _same(
              '${invoice.number}: its rates',
              '${stated.rates}',
              '${{for (final t in invoice.vatTotals) _rate(t.category, '${t.percent}'): (sign * t.netCents, sign * t.vatCents)}}',
            ),
        ],
]);

String? _eInvoicesComeToZero(
  MadeUpDocument document,
  _Stated Function(MadeUpDocument, Invoice) totals,
) {
  final sold = totals(document, document.invoice);
  final back = totals(document, document.wholeCreditNote);
  String amounts(_Stated of) =>
      '${(of.lines, of.net, of.tax, of.gross, of.prepaid, of.due, of.rates)}';
  return _first([
    _same('that the invoice is a credit note', sold.givesBack, false),
    _same('that the credit note is one', back.givesBack, true),
    _same('what the credit note gives back', amounts(back), amounts(sold)),
  ]);
}
