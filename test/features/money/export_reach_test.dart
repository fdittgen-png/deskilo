// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How far an export reaches with a till, and the lines of the accountant's list for the days the till closed.
import 'package:deskilo/features/money/domain/accountant_csv.dart';
import 'package:deskilo/features/money/domain/accountant_handoff.dart';
import 'package:deskilo/features/money/domain/accountant_till_lines.dart';
import 'package:deskilo/features/money/domain/export_reach.dart';
import 'package:deskilo/features/money/domain/till_vat_days.dart';
import 'package:flutter_test/flutter_test.dart';

import 'goods_due_fixture.dart';
import 'till_in_returns_fake.dart';

/// A day of the till Bar with one rate.
TillVatDay _day(DateTime day, String number, {String currency = 'EUR', String reverses = '', bool open = false, bool leftOut = false, int gross = 1200}) =>
    TillVatDay(day: day, till: 'Bar', number: number, currency: currency, reverses: reverses, open: open, leftOut: leftOut, rates: [
      (percent: 20, category: '', netCents: gross * 5 ~/ 6, grossCents: gross),
    ]);

/// The lines of [days] in plain words.
List<AccountantTillLine> _lines(TillVatDays days) => accountantTillLines(days, zeroCategory: 'E', tillName: (n) => 'Till $n', titleOf: (d) => d.isCorrection ? 'Correction ${d.reverses}' : 'Day');

/// The list with [days] and its report.
({String csv, AccountantHandoff report}) _list(List<AccountantTillLine> till, {List<AccountantTillLine>? told}) {
  final day = DateTime(2027, 4);
  final csv = buildAccountantCsv(invoices: const [], matches: const {}, generatedAt: day, workspaceName: 'Shop', till: till);
  return (csv: csv, report: buildAccountantHandoff(invoices: const [], matches: const {}, csv: csv, generatedAt: day).withTill(told ?? till));
}

void main() {
  final invoice = dueInvoice('A', DateTime(2026, 5, 3, 12), [dueLine('general', 1200, 20, null)]);

  test('the last sale is the latest day of the newest year, and of a window only a day in it', () async {
    final till = FakeTillVatDays()
      ..ofYears = [2026, 2027]
      ..held = TillVatDays(days: [_day(DateTime(2027, 3, 6), 'Z1'), _day(DateTime(2027, 2), 'Z0')]);
    expect(await lastTillSale(till, (workspaceId: 'w', window: null)), DateTime(2027, 3, 6));
    expect(await lastTillSale(null, (workspaceId: 'w', window: null)), isNull);
    till.held = const TillVatDays();
    expect(await lastTillSale(till, (workspaceId: 'w', window: null)), DateTime(2027, 12, 31), reason: 'a year whose sales come to nothing still sold');
    expect(await lastTillSale(till, (workspaceId: 'w', window: (from: DateTime(2026), to: DateTime(2026, 12, 31)))), isNull);
  });

  test('the year is the newest of the two, and never later than the window', () {
    expect(exportYearOf([invoice], DateTime(2027, 3, 6)), 2027);
    expect(exportYearOf([invoice], null), 2026);
    expect(exportYearOf(const [], null), isNull);
    expect(exportYearOf([invoice], null, window: (from: DateTime(2025), to: DateTime(2025, 12, 31))), isNull);
    // the books of a fiscal year from July are read to the last sale, not to the end of a calendar year
    expect(exportLastDay([invoice], DateTime(2027, 3, 6)), DateTime(2027, 3, 6));
    expect(exportLastDay([invoice], DateTime(2026, 2)), DateTime(2026, 5, 3));
  });

  test('a closed day is a line in its own currency whatever the return leaves out; an open day and its correction are named', () {
    final days = TillVatDays(
      days: [
        _day(DateTime(2027, 3, 6), 'Z1'),
        _day(DateTime(2027, 3, 6), 'Z2', currency: 'CHF', leftOut: true),
        _day(DateTime(2027, 3, 7), 'R4', reverses: 'R1', gross: -600),
        _day(DateTime(2027, 3, 8), 'R5', open: true),
        _day(DateTime(2027, 3, 8), 'R6', reverses: 'R5', open: true, gross: -300),
      ],
      unsplit: [(day: DateTime(2027, 3, 8), till: 'Bar', number: 'R7', currency: 'EUR', totalMinor: 400)],
    );
    expect([for (final l in _lines(days)) (l.number, l.title, l.currency, l.category, l.vatCents)], [
      ('Z1', 'Day', 'EUR', 'S', 200),
      ('Z2', 'Day', 'CHF', 'S', 200),
      ('R4', 'Correction R1', 'EUR', 'S', -100),
    ]);
    expect(accountantTillLeftOut(days), [(currency: 'EUR', sales: 2, salesMinor: 1600, corrections: 1, correctionsMinor: 300)]);
  });

  test('the report counts the lines of the till beside the documents, and stops a file that holds others', () {
    final lines = _lines(TillVatDays(days: [_day(DateTime(2027, 3, 6), 'Z1'), _day(DateTime(2027, 3, 7), 'R4', reverses: 'R1', gross: -600)]));
    final list = _list(lines);
    expect(list.report.clean, isTrue);
    expect(list.report.included, 0);
    expect(list.report.tillLines, 2);
    expect(list.report.totals['EUR']![HandoffTotals.till]!.toJson(), {'count': 2, 'net_minor': 500, 'vat_minor': 100, 'gross_minor': 600});
    expect(_list(lines, told: [lines.first]).report.clean, isFalse);
  });

  test('without a till the list and its report are what they were', () {
    final list = _list(const []);
    expect(list.csv, isNot(contains('till')));
    expect(list.report.toJson(), isNot(contains('till_lines')));
  });
}
