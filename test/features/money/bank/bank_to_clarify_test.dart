// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A movement nobody can explain yet: it has a place of its own in the list of the statement and in the report, with its
// note and its total, and it is not counted as explained.
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement_check.dart';
import 'package:deskilo/features/money/domain/bank/reconciliation_report.dart';
import 'package:deskilo/features/money/presentation/bank_reconciliation_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bank_entries_page.dart';

void main() {
  group('on the page', () {
    late BankEntriesPage page;

    // 1: a charge, booked; 2: open; 3 and 4: to clarify, the second without a note.
    setUp(() async {
      page = await BankEntriesPage.of(const [
        (cents: -1890, month: 10, iban: '', text: 'Charge'),
        (cents: -4000, month: 10, iban: '', text: 'Shop'),
        (cents: -1200, month: 10, iban: '', text: 'Card 4711'),
        (cents: 300, month: 10, iban: '', text: 'Unknown'),
      ]);
      await page.book(1);
      for (final (position, note) in [(3, 'Whose card was this?'), (4, '')]) {
        final line = await page.line(position);
        await page.bank.setAside(line.id, kind: BankSetAsideKind.toClarify, note: note, requestId: 'wait$position');
      }
    });

    /// How far down the movement [position] stands.
    Future<double> top(WidgetTester tester, int position) async =>
        tester.getTopLeft(find.byKey(ValueKey('bank-line-tile-${(await page.line(position)).id}'))).dy;

    testWidgets('what waits stands together first, under its number and its total', (tester) async {
      await page.pump(tester);
      final heading = find.byKey(const ValueKey('bank-lines-to-clarify'));
      expect(find.descendant(of: heading, matching: find.text('To clarify (2)')), findsOneWidget);
      expect(find.descendant(of: heading, matching: find.text('-€9.00')), findsOneWidget);
      expect(tester.getTopLeft(heading).dy, lessThan(await top(tester, 3)));
      expect(await top(tester, 3), lessThan(await top(tester, 4)));
      expect(await top(tester, 4), lessThan(await top(tester, 1)));
      expect(find.textContaining('To clarify: Whose card was this?'), findsOneWidget);
      expect(find.textContaining('1 of 4'), findsOneWidget, reason: 'only the charge is explained');
    });

    testWidgets('it is still decided from there, and leaves the place with its end', (tester) async {
      await page.pump(tester);
      for (final position in [3, 4]) {
        await page.open(tester, position);
        await page.press(tester, 'bank-not-invoice');
        await page.press(tester, 'bank-ends-book');
      }
      expect((await page.line(3)).booked.entries, hasLength(1));
      expect(find.byKey(const ValueKey('bank-lines-to-clarify')), findsNothing);
      expect(await top(tester, 1), lessThan(await top(tester, 3)));
    });

    testWidgets('the place stands on a phone with text twice as large', (tester) async {
      await page.pump(tester, size: const Size(390, 844), scale: 2);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('bank-lines-to-clarify')), 60, scrollable: find.byType(Scrollable).last);
      expect(tester.takeException(), isNull);
    });
  });

  test('the report lists it between set aside and open, each list with its total', () {
    final day = DateTime.utc(2026, 10, 21);
    StoredBankLine line(int position, int cents, BankLineStatus status, {String? waits}) => StoredBankLine(
      id: 'l$position',
      position: position,
      bookingDate: day,
      valueDate: day,
      amountCents: cents,
      currency: 'EUR',
      status: status,
      booked: BankLineBooked(toClarify: waits == null ? null : BankToClarify(day: day, note: waits)),
    );
    final report = BankReconciliationReport(
      statement: StoredBankStatement(
        id: 's', format: BankFileFormat.camt053, account: 'a', currency: 'EUR', from: day, to: day, lineCount: 6, openCount: 3),
      lines: [
        line(1, 5000, BankLineStatus.matched),
        line(2, -2000, BankLineStatus.reconciled),
        line(3, -700, BankLineStatus.setAside),
        line(4, -1200, BankLineStatus.open, waits: 'Whose card was this?'),
        line(5, 300, BankLineStatus.open, waits: ''),
        line(6, -450, BankLineStatus.open),
      ],
    );
    expect(BankReportSection.values.map((s) => s.name), ['matched', 'setAside', 'toClarify', 'open']);
    expect(report.linesOf(BankReportSection.toClarify).map((l) => l.id), ['l4', 'l5']);
    expect(report.linesOf(BankReportSection.open).map((l) => l.id), ['l6']);
    expect((report.check.explained, report.check.movements), (3, 6));
    expect(BankStatementCheck.of(report.statement, report.lines, const []).explained, 3);

    final rows = bankReconciliationReportData(
      report,
      words: bankReconciliationWordsOf(lookupAppLocalizations(const Locale('en')), names: const {}),
      money: (cents, currency) => '$cents',
      date: (day) => 'day',
    )['book_rows']! as List<Map<String, Object?>>;
    final headings = [for (final r in rows) if (r['heading'] == true) r['label']];
    expect(headings, ['Matched (2)', 'Set aside (1)', 'To clarify (2)', 'Open (1)']);
    expect([for (final r in rows) if (r['strong'] == true) r['balance']], ['3000', '-700', '-900', '-450']);
    expect(rows.where((r) => '${r['detail']}'.contains('To clarify: Whose card was this?')), hasLength(1));
  });
}
