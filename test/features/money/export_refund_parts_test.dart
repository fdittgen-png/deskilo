// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every export the app writes from documents tells a credit note that was paid back in parts as the server's postings
// do: each part on its own day, nothing at the bank for a part kept as credit nor for what was paid from it, and a
// write-off of what was still due. A credit note paid back in one amount gives the same bytes with and without its
// part. Seeded year: CN-1 of 50.00, INV-2 paid 120.00, INV-3.
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/accountant_csv.dart';
import 'package:deskilo/features/money/domain/accounting_journals.dart';
import 'package:deskilo/features/money/domain/accounting_view.dart';
import 'package:deskilo/features/money/domain/audit_trail.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/datev_collective.dart';
import 'support/sage_files.dart';
import 'support/seeded_export_year.dart';

final _note = SeededExportYear.creditNote;
final _inv2 = SeededExportYear.inv2;
final _inv3 = SeededExportYear.inv3;

CreditNoteRefund _part(int cents, int day, [RefundWay? way, int? recorded, String id = '']) => CreditNoteRefund(
  id: id,
  invoiceId: _note.id,
  amountCents: cents,
  paidAt: DateTime(2026, 6, day),
  recordedAt: recorded == null ? null : DateTime(2026, 6, recorded),
  way: way,
);

/// The year with CN-1 given back on 12 June, as [refunds] when they are known.
Map<String, InvoiceMatch> _year({List<CreditNoteRefund> refunds = const [], int kept = 0}) => {
  ...SeededExportYear.matches,
  _inv2.id: SeededExportYear.matches[_inv2.id]!.copyWith(keptCreditCents: kept),
  _note.id: InvoiceMatch(
    invoiceId: _note.id,
    paidCents: refunds.isEmpty ? 5000 : refunds.fold(0, (sum, r) => sum + r.amountCents),
    resolution: MatchResolution.refunded.wire,
    matchedAt: DateTime(2026, 6, 12),
    refunds: refunds,
  ),
};

String _fec(Map<String, InvoiceMatch> matches, [List<Invoice>? invoices]) => buildFecFile(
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

String _datev(Map<String, InvoiceMatch> matches, [List<Invoice>? invoices]) => buildDatevFile(
  DatevRequest(
    currency: 'EUR',
    detail: datevCollective,
    invoices: invoices ?? SeededExportYear.invoices,
    matches: matches,
    accounts: DatevAccounts(reference: ActiveTaxReference.current, chartCountry: 'DE'),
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
    sageOfInvoices(invoices ?? SeededExportYear.invoices, matches, country: 'FR');

String _saft(Map<String, InvoiceMatch> matches, [List<Invoice>? invoices]) => buildSafTFile(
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

String _csv(Map<String, InvoiceMatch> matches) => buildAccountantCsv(
  invoices: SeededExportYear.invoices,
  matches: matches,
  generatedAt: DateTime(2027, 1, 5),
  workspaceName: 'Cowork',
);

List<AuditEvent> _trail(Map<String, InvoiceMatch> matches) =>
    buildAuditEvents(invoices: SeededExportYear.invoices, matches: matches, timezone: 'Europe/Paris', ledger: SeededExportYear.ledger);

/// The FEC rows of [file] whose entry number starts with [number]: number, day, account, debit, credit.
List<String> _fecRows(String file, String number) => [
  for (final l in file.split('\r\n').map((l) => l.split('\t')))
    if (l.length > 12 && l[2].startsWith(number)) [l[2], l[3], l[4], l[11], l[12]].join(' '),
];

/// A small book with every role the year needs.
PostingBook _book() {
  const roles = {
    BookRole.customers: '411',
    BookRole.bank: '512',
    BookRole.revenue: '706',
    BookRole.vatOutput: '44571',
    BookRole.writeOff: '654',
    BookRole.expenses: '625',
    BookRole.vatPending: '44574',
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
            '44571' || '44574' => AccountType.liability,
            '625' || '654' => AccountType.expense,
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

/// The entries the book's rules post, in the order of the server: by day, then by journal and by document.
List<Posting> _entries(Map<String, InvoiceMatch> matches) => [
  ...postingsOf(
    invoices: SeededExportYear.invoices,
    matches: matches,
    book: _book(),
    groupOf: (_) => 'standard',
  ).postings,
]..sort((a, b) {
  final byDay = a.date.compareTo(b.date);
  if (byDay != 0) return byDay;
  final byJournal = a.journal.index.compareTo(b.journal.index);
  return byJournal != 0 ? byJournal : a.documentNumber.compareTo(b.documentNumber);
});

/// The day of each bank entry of CN-1 in the FEC and in the SAF-T file written from [_entries], by its number.
(Map<String, String>, Map<String, String>) _entryDays(Map<String, InvoiceMatch> matches) {
  final fec = buildFecFromPostings(
    _entries(matches),
    accountNames: const {},
    parties: {
      for (final (n, i) in SeededExportYear.invoices.indexed)
        i.id: PostingParty(kind: 'member', number: 'M${n + 1}', name: i.memberName),
    },
    journals: accountingJournalsOf(const {}),
  );
  expect(fec.blockers, isEmpty);
  return (
    {for (final r in _fecRows(fec.file, 'BQ-CN-1').map((r) => r.split(' '))) r[0]: r[1]},
    {
      for (final (_, _, entries) in safTPostedJournals(_entries(matches)))
        for (final t in entries)
          if (t.id.startsWith('BQ-CN-1')) t.id: isoDay(t.date).replaceAll('-', ''),
    },
  );
}

/// What the book's rules post for the document [number] beside the document itself: day, then each line.
List<String> _posted(Map<String, InvoiceMatch> matches, String number, [List<Invoice>? invoices]) {
  final set = postingsOf(
    invoices: invoices ?? SeededExportYear.invoices,
    matches: matches,
    book: _book(),
    groupOf: (_) => 'standard',
  );
  expect(set.blockers, isEmpty);
  expect(set.postings.every((p) => p.balanced), isTrue);
  return [
    for (final p in set.postings)
      if (p.documentNumber == number && p.journal != PostingJournal.sales ||
          p.documentNumber == number && p.kind == PostingKind.writeOff)
        '${p.date.month}-${p.date.day} ${[
          for (final l in p.lines) '${l.accountCode}:${l.debit.minor - l.credit.minor}',
        ].join(' ')}',
  ];
}

void main() {
  test('one payout gives the same bytes with and without its part', () {
    final without = _year(), told = _year(refunds: [_part(5000, 12)]);
    for (final file in [_fec, _datev, _sage, _saft]) {
      expect(file(told), file(without));
    }
    expect(_csv(told), _csv(without));
    String trail(Map<String, InvoiceMatch> m) => buildAuditTrailCsv(
      events: _trail(m),
      generatedAt: DateTime(2027, 1, 5),
      workspaceName: 'Cowork',
      currencyCode: 'EUR',
    );
    expect(trail(told), trail(without));
    expect(_posted(told, 'CN-1'), _posted(without, 'CN-1'));
    expect(_posted(told, 'CN-1'), hasLength(1));
  });

  group('two parts on two days', () {
    final m = _year(refunds: [_part(2000, 10, RefundWay.transfer), _part(3000, 12, RefundWay.cash)]);

    test('FEC', () {
      expect(_fecRows(_fec(m), 'BQ-CN-1-R'), [
        'BQ-CN-1-R 20260610 411000 20,00 0,00',
        'BQ-CN-1-R 20260610 512000 0,00 20,00',
        'BQ-CN-1-R2 20260612 411000 30,00 0,00',
        'BQ-CN-1-R2 20260612 512000 0,00 30,00',
      ]);
    });

    test('DATEV and Sage', () {
      final datev = _datev(m).split('\r\n').where((l) => l.contains('Erstattung CN-1')).map((l) => l.split(';'));
      expect([for (final f in datev) (f[0], f[9])], [('20,00', '1006'), ('30,00', '1206')]);
      final sage = _sage(m).split('\r\n').where((l) => l.startsWith('SP,')).toList();
      expect(sage, hasLength(2));
      expect(sage.first, allOf(contains('10/06/2026'), contains('20.00')));
      expect(sage.last, allOf(contains('12/06/2026'), contains('30.00')));
    });

    test('SAF-T', () {
      final xml = _saft(m);
      for (final (id, day, cents) in [('CN-1-P', '2026-06-10', '20.00'), ('CN-1-P2', '2026-06-12', '30.00')]) {
        final start = xml.indexOf('<TransactionID>$id</TransactionID>');
        expect(start, greaterThan(0), reason: id);
        final t = xml.substring(start, xml.indexOf('</Transaction>', start));
        expect(t, allOf(contains(day), contains('<DebitAmount>$cents</DebitAmount>')));
      }
    });

    test('the rules of the book', () {
      expect(_posted(m, 'CN-1'), ['6-10 512:-2000 411:2000', '6-12 512:-3000 411:3000']);
    });

    test('the lists say each part', () {
      final events = _trail(m).where((e) => e.kind == 'payment' && e.reference == 'CN-1');
      expect([for (final e in events) (e.at.day, e.amountCents)], [(10, 2000), (12, 3000)]);
      expect(_csv(m), contains('2026-06-10 20.00; 2026-06-12 30.00'));
    });
  });

  group('a third part, recorded last with the earliest day', () {
    final first = _part(2000, 10, RefundWay.transfer, 10), second = _part(1500, 12, RefundWay.cash, 12);
    final third = _part(1500, 8, RefundWay.cash, 14);
    final before = _year(refunds: [first, second]);
    final after = _year(refunds: creditNoteRefundsByNote([first, second, third])[_note.id]!);

    /// The day of each entry of the FEC, by its number.
    Map<String, String> fec(Map<String, InvoiceMatch> m) => {
      for (final r in _fecRows(_fec(m), 'BQ-CN-1-R').map((r) => r.split(' '))) r[0]: r[1],
    };

    /// The day of each transaction of the bank for CN-1, by its id, and every payment reference of the file.
    (Map<String, String>, List<String>) saft(Map<String, InvoiceMatch> m) {
      final xml = _saft(m);
      return (
        {
          for (final t in RegExp(
            r'<TransactionID>(CN-1-P\d*)</TransactionID>.*?<TransactionDate>([^<]*)<',
            dotAll: true,
          ).allMatches(xml))
            t[1]!: t[2]!,
        },
        [for (final t in RegExp('<PaymentRefNo>([^<]*)<').allMatches(xml)) t[1]!],
      );
    }

    test('FEC: the first two keep their numbers', () {
      expect(fec(before), {'BQ-CN-1-R': '20260610', 'BQ-CN-1-R2': '20260612'});
      expect(fec(after), {...fec(before), 'BQ-CN-1-R3': '20260608'});
    });

    test('SAF-T: the first two keep their numbers, and every payment has a reference of its own', () {
      expect(saft(before).$1, {'CN-1-P': '2026-06-10', 'CN-1-P2': '2026-06-12'});
      expect(saft(after).$1, {...saft(before).$1, 'CN-1-P3': '2026-06-08'});
      expect(saft(before).$2.where((r) => r.startsWith('CN-1')), ['CN-1', 'CN-1-P2']);
      expect(saft(after).$2.where((r) => r.startsWith('CN-1')), unorderedEquals(['CN-1', 'CN-1-P2', 'CN-1-P3']));
      expect(saft(after).$2.toSet(), hasLength(saft(after).$2.length));
    });

    test('the files of a local book: the first two keep their numbers', () {
      final (fecBefore, saftBefore) = _entryDays(before);
      final (fecAfter, saftAfter) = _entryDays(after);
      expect(fecBefore, {'BQ-CN-1': '20260610', 'BQ-CN-1-2': '20260612'});
      expect(fecAfter, {...fecBefore, 'BQ-CN-1-3': '20260608'});
      expect(saftBefore, fecBefore);
      expect(saftAfter, fecAfter);
    });

    test('a part whose recording is not told comes first, equal ones by their id', () {
      final m = _year(
        refunds: [
          _part(1000, 5, RefundWay.cash, 14, 'b'),
          _part(1500, 7, RefundWay.cash, 14, 'a'),
          _part(2500, 12),
        ],
      );
      expect(fec(m), {'BQ-CN-1-R': '20260612', 'BQ-CN-1-R2': '20260607', 'BQ-CN-1-R3': '20260605'});
    });
  });

  group('a part kept as credit, then used on an invoice', () {
    final m = _year(refunds: [_part(2000, 10, RefundWay.transfer), _part(3000, 12, RefundWay.credit)], kept: 3000);
    final whole = _year(kept: 12000);

    test('no money moves at the bank for either', () {
      expect(_fecRows(_fec(m), 'BQ-CN-1-R'), hasLength(2));
      expect(_fecRows(_fec(m), 'BQ-INV-2-P').first, endsWith('90,00 0,00'));
      expect(_fecRows(_fec(whole), 'BQ-INV-2-P'), isEmpty);
      expect(_datev(m), isNot(contains('30,00;"S";"EUR";;;;1200')));
      final datev = _datev(m).split('\r\n').where((l) => l.contains('Zahlung INV-2')).single;
      expect(datev, startsWith('90,00;'));
      expect(_datev(whole), isNot(contains('Zahlung INV-2')));
      expect(_sage(m).split('\r\n').where((l) => l.contains('Payment INV-2')).single, contains('90.00'));
      expect(_sage(whole), isNot(contains('Payment INV-2')));
      expect(_saft(m), isNot(contains('CN-1-P2')));
      expect(_saft(whole), isNot(contains('<TransactionID>INV-2-P</TransactionID>')));
      expect(_posted(m, 'CN-1'), ['6-10 512:-2000 411:2000']);
      expect(_posted(m, 'INV-2'), ['4-20 512:9000 411:-9000']);
      expect(_posted(whole, 'INV-2'), isEmpty);
    });

    test('the trail names the part that was kept', () {
      final kept = _trail(m).where((e) => e.reference == 'CN-1' && e.description == 'Kept as credit');
      expect(kept.single.amountCents, 3000);
    });

    test('a settlement gives the money to its oldest documents first', () {
      final s = SeededExportYear.settlement;
      final match = SeededExportYear.acceptanceMatches[s.id]!.copyWith(keptCreditCents: 10000);
      final view = accountingView(SeededExportYear.acceptanceInvoices, {s.id: match});
      final parts = [view.matches[SeededExportYear.inv4.id]!, view.matches[SeededExportYear.inv5.id]!];
      final received = [for (final p in parts) p.paidCents - p.keptCreditCents];
      expect(received.fold(0, (a, b) => a + b), 6220);
      expect(received.first, 6220.clamp(0, SeededExportYear.inv4.totalCents));
    });
  });

  test('a write-off after a credit note gives up what was still due', () {
    final invoice = _inv3.copyWith(
      totalCents: 173680,
      lines: [_inv3.lines.single.copyWith(amountCents: 173680)],
      vatTotals: [
        const InvoiceVatTotal(percent: 20, category: 'S', grossCents: 173680, netCents: 144733, vatCents: 28947),
      ],
    );
    final m = {
      invoice.id: InvoiceMatch(
        invoiceId: invoice.id,
        paidCents: 0,
        writeoffCents: 155920,
        resolution: MatchResolution.underAccepted.wire,
        matchedAt: DateTime(2026, 5, 20),
        writeoffAt: DateTime(2026, 5, 25),
      ),
    };
    final fec = _fecRows(_fec(m, [invoice]), 'OD-INV-3-W');
    expect(fec.first, 'OD-INV-3-W 20260525 654000 1559,20 0,00');
    expect(_datev(m, [invoice]).split('\r\n').singleWhere((l) => l.contains('Forderungsverlust')), startsWith('1559,20;'));
    expect(_sage(m, [invoice]).split('\r\n').where((l) => l.contains('Write-off') && l.contains('1559.20')), hasLength(2));
    final xml = _saft(m, [invoice]);
    expect(xml.substring(xml.indexOf('INV-3-W')), contains('<DebitAmount>1559.20</DebitAmount>'));
    // the book's own rule takes the tax of the given-up amount back
    expect(_posted(m, 'INV-3', [invoice]), ['5-25 654:129934 44571:25986 411:-155920']);
    final trail = buildAuditEvents(invoices: [invoice], matches: m, timezone: 'Europe/Paris');
    expect(trail.singleWhere((e) => e.kind == 'writeoff').amountCents, -155920);
  });

  test('the tax of a credit note falls on the day of each part', () {
    final m = _year(refunds: [_part(2000, 10, RefundWay.transfer), _part(3000, 12, RefundWay.credit)]);
    expect([for (final p in paymentsOf(m[_note.id], const [])) (p.on.day, p.cents)], [(10, 2000), (12, 3000)]);
  });
}
