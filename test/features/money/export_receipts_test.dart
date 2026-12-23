// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every export the app writes from documents shows the money of an invoice once, each payment on its own day: a payment
// in parts in the month of each part, nothing for what was paid from a kept credit, and the payments of a grouping on
// the invoices they pay. A payment that waited for its approval says when the money came in.
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accounting_journals.dart';
import 'package:deskilo/features/money/domain/accounting_view.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/datev_collective.dart';
import 'support/sage_files.dart';
import 'support/seeded_export_year.dart';

String _fec(Map<String, InvoiceMatch> matches, [List<Invoice>? invoices]) =>
    buildFecFile(
      FecRequest(
        dayOf: WorkspaceTime.dateOf,
        currency: 'EUR',
        invoices: invoices ?? SeededExportYear.invoices,
        matches: matches,
        company: seededCompany,
        accounts: FecAccounts(
          reference: ActiveTaxReference.current,
          chartCountry: 'FR',
          journals: accountingJournalsOf(const {}),
        ),
        lineText: (l) => l.label,
        ledger: SeededExportYear.ledger,
        reference: ActiveTaxReference.current,
      ),
    );

String _datev(Map<String, InvoiceMatch> matches, [List<Invoice>? invoices]) =>
    buildDatevFile(
      DatevRequest(
        currency: 'EUR',
        detail: datevCollective,
        invoices: invoices ?? SeededExportYear.invoices,
        matches: matches,
        accounts: DatevAccounts(
          reference: ActiveTaxReference.current,
          chartCountry: 'DE',
        ),
        from: DateTime(2026),
        to: DateTime(2026, 12, 31),
        generatedAt: DateTime(2027, 1, 5),
        consultantNumber: '1001',
        clientNumber: '20002',
        ledger: SeededExportYear.ledger,
        dayOf: WorkspaceTime.dateOf,
      ),
    );

String _sage(Map<String, InvoiceMatch> matches, [List<Invoice>? invoices]) =>
    sageOfInvoices(
      invoices ?? SeededExportYear.invoices,
      matches,
      country: 'FR',
    );

String _saft(Map<String, InvoiceMatch> matches, [List<Invoice>? invoices]) =>
    buildSafTFile(
      SafTRequest(
        invoices: invoices ?? SeededExportYear.invoices,
        matches: matches,
        company: seededCompany,
        currency: 'EUR',
        softwareVersion: '1',
        createdAt: DateTime(2027, 1, 5),
        lineText: (l) => l.label,
        ledgerAccounts: const SafTLedgerAccounts(
          customers: '411',
          revenue: '706',
          bank: '512',
          vat: '4457',
          writeOff: '654',
        ),
        reference: ActiveTaxReference.current,
      ),
    );

/// The FEC rows of [file] whose entry number starts with [number]: number, day, account, debit, credit.
List<String> _fecRows(String file, String number) => [
  for (final l in file.split('\r\n').map((l) => l.split('\t')))
    if (l.length > 12 && l[2].startsWith(number))
      [l[2], l[3], l[4], l[11], l[12]].join(' '),
];

/// A small book with every role the year needs.
PostingBook _book() {
  const roles = {
    BookRole.customers: '411',
    BookRole.bank: '512',
    BookRole.revenue: '706',
    BookRole.vatOutput: '44571',
  };
  return PostingBook(
    issuerSiteId: 'site',
    accounts: [
      for (final code in roles.values)
        BookAccount(
          id: code,
          workspaceId: 'ws',
          issuerSiteId: 'site',
          code: code,
          name: code,
          type: switch (code) {
            '706' => AccountType.income,
            '44571' => AccountType.liability,
            _ => AccountType.asset,
          },
          isPosting: true,
          origin: AccountOrigin.manual,
          revision: 1,
        ),
    ],
    mappings: [
      for (final MapEntry(key: role, value: code) in roles.entries)
        BookMapping(
          id: role.wire,
          workspaceId: 'ws',
          issuerSiteId: 'site',
          role: role,
          accountId: code,
          effectiveFrom: DateTime(2020),
          revision: 1,
        ),
    ],
  );
}

/// The entries the book's rules post for [invoices].
List<Posting> _entries(Map<String, InvoiceMatch> matches, List<Invoice> invoices) =>
    postingsOf(invoices: invoices, matches: matches, book: _book(), groupOf: (_) => 'standard').postings;

final _b = _invoice('INV-B', 10000);

/// An invoice of [gross] cents with 20 % of tax.
Invoice _invoice(
  String id,
  int gross, {
  InvoiceKind kind = InvoiceKind.full,
  List<Invoice> settles = const [],
}) {
  final vat = gross - (gross / 1.2).round();
  return SeededExportYear.inv2.copyWith(
    id: id,
    number: id,
    kind: kind,
    settles: [
      for (final s in settles)
        SettledSource(
          invoiceId: s.id,
          number: s.number,
          period: s.period,
          totalCents: s.totalCents,
        ),
    ],
    lines: [
      InvoiceLine(
        kind: 'subscription',
        label: '100',
        amountCents: gross,
        vatPercent: 20,
      ),
    ],
    totalCents: gross,
    vatTotals: [
      InvoiceVatTotal(
        percent: 20,
        category: 'S',
        grossCents: gross,
        netCents: gross - vat,
        vatCents: vat,
      ),
    ],
  );
}

/// A receipt of [cents] on the [day] of [month].
InvoiceReceipt _receipt(
  int cents,
  int month,
  int day, {
  int part = 1,
  String of = 'INV-B',
  DateTime? receivedOn,
}) => InvoiceReceipt(
  invoiceId: of,
  day: DateTime(2026, month, day),
  cents: cents,
  part: part,
  receivedOn: receivedOn,
);

/// The match of the invoice [id], paid with [paid] cents by the entries [receipts], matched in [month].
InvoiceMatch _paid(
  int paid,
  List<InvoiceReceipt>? receipts, {
  String id = 'INV-B',
  int kept = 0,
  int month = 12,
}) => InvoiceMatch(
  invoiceId: id,
  paidCents: paid,
  keptCreditCents: kept,
  resolution: MatchResolution.exact.wire,
  matchedAt: DateTime(2026, month, 6),
  receipts: receipts,
);

/// What a file puts on the bank account: the month and the cents of each entry.
typedef _Bank = List<(int, int)>;

/// The entries that [pattern] finds in [file], by its groups 'month' and 'amount'.
_Bank _bankRows(String file, String pattern) => [
  for (final m in RegExp(
    pattern,
    multiLine: true,
    dotAll: false,
  ).allMatches(file))
    (
      int.parse(m.namedGroup('month')!),
      int.parse(m.namedGroup('amount')!.replaceAll(RegExp('[.,]'), '')),
    ),
];

/// Every format with the entries it writes on the bank account.
final _banks =
    <String, _Bank Function(Map<String, InvoiceMatch>, List<Invoice>)>{
      'FEC': (m, i) => _bankRows(
        _fec(m, i),
        r'^BQ\t[^\t]*\t[^\t]*\t2026(?<month>\d\d)\d\d\t512[^\t]*\t(?:[^\t]*\t){6}(?<amount>[\d,]+)\t',
      ),
      'DATEV': (m, i) => _bankRows(
        _datev(m, i),
        r'^(?<amount>[\d,]+);"S";"EUR";;;;1200;10000;;\d\d(?<month>\d\d);',
      ),
      'Sage': (m, i) => _bankRows(
        _sage(m, i),
        r'^SR,.*,\d\d/(?<month>\d\d)/2026,.*",(?<amount>[\d.]+),T9,',
      ),
      'SAF-T': (m, i) => _bankRows(
        _saft(m, i),
        r'<TransactionID>[^<]*-P\d*</TransactionID>\s*<Period>(?<month>\d+)</Period>'
        r'(?:\s*<(?!DebitAmount)[^>]*>[^<\n]*(?:</\w+>)?)*?\s*<DebitAmount>(?<amount>[\d.]+)<',
      ),
      'local book': (m, i) => [
        for (final p in _entries(m, i))
          for (final l in p.lines)
            if (l.accountCode == '512')
              (p.date.month, l.debit.minor - l.credit.minor),
      ],
    };

/// The FEC written from the entries [postings] of a local book.
String _fecOfBook(List<Posting> postings) {
  final fec = buildFecFromPostings(
    postings,
    accountNames: const {},
    parties: const {
      'INV-B': PostingParty(kind: 'member', number: 'M1', name: 'Ana'),
    },
    journals: accountingJournalsOf(const {}),
  );
  expect(fec.blockers, isEmpty);
  return fec.file;
}

/// The numbers of the bank entries in a FEC, each once per entry.
List<String> _fecNumbers(String file) => [
  for (final r in _fecRows(file, 'BQ-').map((r) => r.split(' ')))
    if (r[2].startsWith('512')) r[0],
];

/// The numbers of the bank entries in a SAF-T file.
List<String> _saftNumbers(String file) => [
  for (final m in RegExp(r'<TransactionID>([^<]*-P\d*)<').allMatches(file))
    m[1]!,
];

/// The gross amounts on which the tax is due by the payments, as month and cents.
_Bank _taxed(
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
  Map<String, List<TaxPointPayment>> told,
) {
  final view = accountingView(invoices, matches);
  return [
    for (final t in vatTaxPointLedger(
      view.invoices,
      matches: view.matches,
      instalments: accountingInstalments(invoices, matches, told),
      basis: VatTaxPointBasis.receipt,
      reference: ActiveTaxReference.current,
      dayOf: WorkspaceTime.dateOf,
    ))
      (t.on.month, t.grossCents),
  ];
}

void main() {
  for (final MapEntry(key: format, value: bank) in _banks.entries) {
    test(
      '$format: money kept as credit is booked once, on the invoice it came in for',
      () {
        final a = _invoice('INV-A', 10000);
        final matches = {
          a.id: _paid(15000, null, id: a.id, month: 11),
          _b.id: _paid(5000, const [], kept: 5000),
        };
        expect(bank(matches, [a, _b]), [(11, 15000)]);
      },
    );

    test(
      '$format: an invoice paid in two parts has each part in its own month',
      () {
        final matches = {
          _b.id: _paid(10000, [
            _receipt(6000, 11, 15),
            _receipt(4000, 12, 6, part: 2),
          ]),
        };
        expect(bank(matches, [_b]), [(11, 6000), (12, 4000)]);
      },
    );

    test(
      '$format: the payments of a grouping stand with its invoices, also what is paid above the total',
      () {
        final a = _invoice('INV-A', 6000), b = _invoice('INV-B', 4000);
        final group = _invoice(
          'INV-G',
          10000,
          kind: InvoiceKind.settlement,
          settles: [a, b],
        );
        _Bank written(InvoiceMatch match) {
          final view = accountingView([a, b, group], {group.id: match});
          return bank(view.matches, view.invoices)
            ..sort((x, y) => x.$1 != y.$1 ? x.$1 - y.$1 : x.$2 - y.$2);
        }

        final exact = [
          _receipt(3000, 11, 15, of: a.id),
          _receipt(3000, 12, 6, part: 2, of: a.id),
          _receipt(4000, 12, 6),
        ];
        expect(written(_paid(10000, exact, id: group.id)), [
          (11, 3000),
          (12, 3000),
          (12, 4000),
        ]);
        final over = [_receipt(6000, 12, 6, of: a.id), _receipt(9000, 12, 6)];
        expect(written(_paid(15000, over, id: group.id)), [
          (12, 6000),
          (12, 9000),
        ]);
      },
    );
  }

  test('the tax due on payment follows the payments of a grouping, and never counts more than its total', () {
    final a = _invoice('INV-A', 6000), b = _invoice('INV-B', 4000);
    final group = _invoice(
      'INV-G',
      10000,
      kind: InvoiceKind.settlement,
      settles: [a, b],
    );
    _Bank taxed(int paid, List<TaxPointPayment> told) => _taxed(
      [a, b, group],
      {group.id: _paid(paid, const [], id: group.id)},
      {group.id: told},
    );
    expect(
      taxed(10000, [
        TaxPointPayment(DateTime(2026, 11, 15), 3000),
        TaxPointPayment(DateTime(2026, 12, 6), 7000),
      ]),
      [(11, 3000), (12, 3000), (12, 4000)],
    );
    expect(taxed(15000, [TaxPointPayment(DateTime(2026, 12, 6), 15000)]), [
      (12, 6000),
      (12, 4000),
    ]);
  });

  test(
    'a file of one month of a local book holds the payment of that month',
    () {
      final matches = {
        _b.id: _paid(10000, [
          _receipt(6000, 11, 15),
          _receipt(4000, 12, 6, part: 2),
        ]),
      };
      String month(int m) => _fecOfBook([
        for (final p in _entries(matches, [_b]))
          if (p.date.month == m) p,
      ]);
      expect(
        _fecRows(month(11), 'BQ-').first,
        'BQ-INV-B 20261115 512 60,00 0,00',
      );
      expect(
        _fecRows(month(12), 'BQ-').first,
        'BQ-INV-B-2 20261206 512 40,00 0,00',
      );
    },
  );

  group('a payment that waited for its approval says when the money came in, a plain one has its usual text', () {
    final waited = {
      _b.id: _paid(10000, [
        _receipt(10000, 12, 6, receivedOn: DateTime(2026, 11, 28)),
      ]),
    };
    final plain = {_b.id: _paid(10000, null)};
    void says(
      String Function(Map<String, InvoiceMatch>, [List<Invoice>?]) write,
      String text,
      String day,
    ) {
      expect(write(waited, [_b]), contains('$text, $day'));
      expect(
        write(plain, [_b]),
        allOf(contains(text), isNot(contains('$text,'))),
      );
    }

    test('FEC', () => says(_fec, 'Règlement INV-B', 'reçu le 28.11.2026\t'));
    test(
      'DATEV',
      () => says(_datev, 'Zahlung INV-B', 'eingegangen 28.11.2026"'),
    );
    test('Sage', () => says(_sage, 'Payment INV-B', 'received 28.11.2026"'));
    test('SAF-T', () => says(_saft, 'Payment INV-B', 'received 28.11.2026<'));
  });

  test('the payments of an invoice are numbered -P, -P2, -P3', () {
    final matches = {
      _b.id: _paid(10000, [
        _receipt(5000, 11, 15),
        _receipt(3000, 11, 20, part: 2),
        _receipt(2000, 12, 6, part: 3),
      ]),
    };
    expect(_fecNumbers(_fec(matches, [_b])), [
      'BQ-INV-B-P',
      'BQ-INV-B-P2',
      'BQ-INV-B-P3',
    ]);
    expect(_saftNumbers(_saft(matches, [_b])), [
      'INV-B-P',
      'INV-B-P2',
      'INV-B-P3',
    ]);
  });

  test('two months closed with a first payment each give every entry its own number', () {
    // Both closed months tell their payment as the first; [last] is the number of the one after them.
    List<List<String>> numbers(int last) {
      final closed = {
        _b.id: _paid(18000, [_receipt(6000, 11, 15), _receipt(10000, 12, 6), _receipt(2000, 12, 20, part: last)]),
      };
      return [_fecNumbers(_fec(closed, [_b])), _saftNumbers(_saft(closed, [_b]))];
    }

    expect(numbers(3), [
      ['BQ-INV-B-P', 'BQ-INV-B-P2', 'BQ-INV-B-P3'],
      ['INV-B-P', 'INV-B-P2', 'INV-B-P3'],
    ]);
    // The second number is taken, so the doubled one gets the next that is free.
    expect(numbers(2), [
      ['BQ-INV-B-P', 'BQ-INV-B-P3', 'BQ-INV-B-P2'],
      ['INV-B-P', 'INV-B-P3', 'INV-B-P2'],
    ]);
  });
}
