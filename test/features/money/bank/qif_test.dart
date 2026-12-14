// SPDX-License-Identifier: AGPL-3.0-or-later
// test-inventory: pure rules — a QIF read whole, of the account the person picks
//
// #5067 -- a QIF (synthetic) names no account or currency: it is read as the picked account's, its dates in the order the
// file shows (a day over 12) or else the person's, its amounts with either radix and grouping spaces; a file without
// its header or with a date that is no day is refused with the line named.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/money/domain/bank/bank_file.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:flutter_test/flutter_test.dart';

const _limits = BankFileLimits(maxBytes: 1 << 20, maxLines: 100);
const _iban = 'FR7699999000011234567890152';

List<int> _bytes() =>
    File('test/features/money/fixtures/bank/qif_statement.qif')
        .readAsBytesSync();

BankStatement _read(List<int> bytes, {bool dayFirst = true}) => parseBankFile(
  bytes,
  format: BankFileFormat.qif,
  limits: _limits,
  qif: (account: _iban, currency: 'EUR', dayFirst: dayFirst),
);

void main() {
  test('is detected, and read as the picked account\'s, in its currency', () {
    expect(detectBankFormat(_bytes()), BankFileFormat.qif);
    final s = _read(_bytes());
    expect((s.account, s.currency, s.lines.length), (_iban, 'EUR', 3));
    final [rent, debit, lumi] = s.lines;
    expect(rent.bookingDate, DateTime.utc(2026, 4, 2));
    expect(
      rent.amountCents,
      120000,
      reason: 'a grouping space and a comma radix',
    );
    expect(rent.counterpartyName, 'MARIE DUPRÉ', reason: 'Windows-1252, read');
    expect(rent.remittance, 'LOYER AVRIL');
    expect(rent.transactionId, '0001');
    expect(debit.amountCents, -8900);
    expect(lumi.remittance, contains('F-2026-0042'));
  });

  test(
    'the file\'s own day over 12 decides the order, whatever the person reads',
    () {
      expect(
        _read(_bytes(), dayFirst: false).lines.first.bookingDate,
        DateTime.utc(2026, 4, 2),
      );
    },
  );

  test('ambiguous dates are read in the person\'s order', () {
    const qif = '!Type:Bank\nD04/02/2026\nT10.00\n^\n';
    expect(
      _read(utf8.encode(qif)).lines.single.bookingDate,
      DateTime.utc(2026, 2, 4),
    );
    expect(
      _read(utf8.encode(qif), dayFirst: false).lines.single.bookingDate,
      DateTime.utc(2026, 4, 2),
    );
  });

  test('a file without its header, or a date that is no day, is refused with its line', () {
    expect(
      () => _read(utf8.encode('D02/04/2026\nT10.00\n^\n')),
      throwsA(
        isA<BankFileException>().having(
          (e) => e.problem,
          'problem',
          BankFileProblem.malformed,
        ),
      ),
    );
    expect(
      () => _read(utf8.encode('!Type:Bank\nD31/02/2026\nT10.00\n^\n')),
      throwsA(
        isA<BankFileException>()
            .having((e) => e.problem, 'problem', BankFileProblem.badDate)
            .having((e) => e.line, 'line', 2),
      ),
    );
  });
}
