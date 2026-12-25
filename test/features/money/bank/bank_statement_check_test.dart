// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line on top of a statement: whether its figures add up, whether it
// follows the one before it, and how much of it is explained.

import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement_check.dart';
import 'package:deskilo/features/money/domain/bank/reconciliation_report.dart';
import 'package:flutter_test/flutter_test.dart';

/// A statement of one month of the account A-1.
StoredBankStatement _month(
  int month, {
  int? opening,
  int? closing,
  int firstDay = 1,
  int lastDay = 28,
  String account = 'A-1',
  String currency = 'EUR',
  BankFileFormat format = BankFileFormat.camt053,
}) => StoredBankStatement(
  id: '$account-$currency-$month-$firstDay',
  format: format,
  account: account,
  currency: currency,
  from: DateTime.utc(2026, month, firstDay),
  to: DateTime.utc(2026, month, lastDay),
  lineCount: 6,
  openCount: 1,
  openingCents: opening,
  closingCents: closing,
);

/// Movements of [cents], the first of them still open.
List<StoredBankLine> _lines(List<int> cents) => [
  for (final (n, c) in cents.indexed)
    StoredBankLine(
      id: 'l$n',
      position: n,
      bookingDate: DateTime.utc(2026, 2, 3),
      valueDate: DateTime.utc(2026, 2, 3),
      amountCents: c,
      currency: 'EUR',
      status: n == 0 ? BankLineStatus.open : BankLineStatus.matched,
    ),
];

void main() {
  final january = _month(1, opening: 500000, closing: 814808);

  test('opening and movements are the closing balance, and it follows the last one', () {
    final check = BankStatementCheck.of(_month(2, opening: 814808, closing: 815308), _lines([300, 200]), [january]);
    expect((check.openingCents, check.movementsCents, check.closingCents), (814808, 500, 815308));
    expect((check.differenceCents, check.openingWorkedOut), (0, false));
    expect(check.continuity, BankContinuity.follows);
    expect((check.explained, check.movements), (1, 2));
  });

  test('a movement of which something is free is not explained yet, and stands among the open ones', () {
    final [open, paid] = _lines([300, 200]);
    final part = paid.copyWith(allocated: (parts: const [], creditLeft: 0, leftOnLine: 50));
    expect(BankStatementCheck.of(_month(2), [open, paid], const []).explained, 1);
    expect(BankStatementCheck.of(_month(2), [open, part], const []).explained, 0);
    expect([paid, part].map(BankReportSection.of), [BankReportSection.matched, BankReportSection.open]);
  });

  test('what lies between the two balances is missing, whichever is higher', () {
    final lower = BankStatementCheck.of(_month(3, opening: 309889, closing: 309889), const [], [january]);
    expect((lower.continuity, lower.missingCents), (BankContinuity.missing, 504919));
    final higher = BankStatementCheck.of(_month(3, opening: 814908, closing: 814908), const [], [january]);
    expect((higher.continuity, higher.missingCents), (BankContinuity.missing, 100));
  });

  test('only the last statement before it, of its account and currency, is compared', () {
    final others = [
      january,
      _month(2, opening: 814808, closing: 900000),
      _month(2, closing: 1, account: 'B-2'),
      _month(2, closing: 2, currency: 'CHF'),
      _month(4, opening: 7, closing: 8),
      _month(2, firstDay: 20, format: BankFileFormat.camt054),
    ];
    final march = BankStatementCheck.of(_month(3, opening: 900000, closing: 900000), const [], others);
    expect(march.continuity, BankContinuity.follows);
    expect(BankStatementCheck.of(january, const [], others).continuity, BankContinuity.first);
  });

  test('days in two statements, or a balance the bank did not state, are never called missing', () {
    final overlap = BankStatementCheck.of(_month(1, firstDay: 15, lastDay: 31, opening: 1, closing: 9), _lines([5]), [january]);
    expect((overlap.continuity, overlap.differenceCents), (BankContinuity.overlaps, null));
    final unstated = BankStatementCheck.of(_month(2, opening: 1, closing: 1), const [], [_month(1)]);
    expect((unstated.continuity, unstated.missingCents), (BankContinuity.unknown, null));
    expect(BankStatementCheck.of(_month(2), _lines([5]), [january]).differenceCents, isNull);
  });

  test('an opening balance that was worked out is named so, and counts as one the bank stated', () {
    final same = BankStatementCheck.of(_month(2, closing: 815308), _lines([500]), [january]);
    expect((same.openingCents, same.openingWorkedOut, same.continuity), (814808, true, BankContinuity.follows));
    final other = BankStatementCheck.of(_month(2, closing: 815309), _lines([500]), [january]);
    expect((other.openingWorkedOut, other.continuity, other.missingCents), (true, BankContinuity.missing, 1));
    // Without a closing balance there is nothing to work it out from.
    expect(BankStatementCheck.of(_month(2), _lines([500]), [january]).continuity, BankContinuity.unknown);
  });

  test('figures that do not add up say by how much', () {
    expect(BankStatementCheck.of(_month(2, opening: 100, closing: 250), _lines([100]), const []).differenceCents, 50);
  });
}
