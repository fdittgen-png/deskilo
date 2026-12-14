// SPDX-License-Identifier: AGPL-3.0-or-later
// test-inventory: pure rules — CFONB 120 and camt.052 read whole or refused with the record named
//
// #5067 -- a CFONB 120 statement (synthetic: invented account, names and amounts) is detected and read: the IBAN of its
// RIB, both balances, each movement with its dates, signed amount, entry number, its label continued by its 05 records,
// kind and counterparty; a record of the wrong shape refuses the file with its line. A camt.052 account report is read
// as the statement it is.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/money/domain/bank/bank_file.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:flutter_test/flutter_test.dart';

const _limits = BankFileLimits(maxBytes: 1 << 20, maxLines: 100);

List<int> _bytes(String name) =>
    File('test/features/money/fixtures/bank/$name').readAsBytesSync();

BankStatement _read(List<int> bytes, BankFileFormat format) =>
    parseBankFile(bytes, format: format, limits: _limits);

Matcher _refused(BankFileProblem p, {int? line}) => throwsA(
  isA<BankFileException>()
      .having((e) => e.problem, 'problem', p)
      .having((e) => e.line, 'line', line ?? anything),
);

void main() {
  group('CFONB 120', () {
    final bytes = _bytes('cfonb120_statement.txt');

    test(
      'is detected, and read: the IBAN of its RIB, the currency, both balances',
      () {
        expect(detectBankFormat(bytes), BankFileFormat.cfonb120);
        final s = _read(bytes, BankFileFormat.cfonb120);
        expect(s.account, 'FR7699999000011234567890152');
        expect(s.currency, 'EUR');
        expect(s.openingCents, 500000);
        expect(s.closingCents, 634850);
        expect(s.lines, hasLength(4));
      },
    );

    test('each movement: dates, signed amount, entry number, label with its 05, kind and counterparty', () {
      final [rent, lumi, debit, fee] = _read(
        bytes,
        BankFileFormat.cfonb120,
      ).lines;
      expect(rent.bookingDate, DateTime.utc(2026, 4, 2));
      expect(rent.amountCents, 120000);
      expect(rent.kind, BankLineKind.instantTransfer);
      expect(
        rent.counterpartyName,
        'MARIE DUPRÉ LOYER AVRIL 2026',
        reason: 'the 04 label, continued by its 05',
      );
      expect(rent.remittance, 'VIR INST MARIE DUPRÉ LOYER AVRIL 2026');
      expect(rent.transactionId, '2026-04-02/0000001');
      expect(lumi.amountCents, 25000);
      expect(
        lumi.remittance,
        contains('F-2026-0042'),
        reason: 'an invoice number in the label stays findable',
      );
      expect(lumi.endToEndId, 'F-2026-0042');
      expect(debit.amountCents, -8900);
      expect(debit.kind, BankLineKind.directDebit);
      expect(fee.amountCents, -1250);
      expect(fee.kind, BankLineKind.fee);
    });

    test('a record of the wrong shape refuses the file, with its line', () {
      final lines = latin1.decode(bytes).split('\r\n');
      final shortRecord = [...lines]..[2] = lines[2].substring(0, 60);
      expect(
        () => _read(
          latin1.encode(shortRecord.join('\r\n')),
          BankFileFormat.cfonb120,
        ),
        _refused(BankFileProblem.malformed, line: 3),
      );
      final badSign = [...lines]
        ..[1] = '${lines[1].substring(0, 103)}X${lines[1].substring(104)}';
      expect(
        () =>
            _read(latin1.encode(badSign.join('\r\n')), BankFileFormat.cfonb120),
        _refused(BankFileProblem.badAmount, line: 2),
      );
      final badDate = [...lines]
        ..[1] = '${lines[1].substring(0, 34)}320426${lines[1].substring(40)}';
      expect(
        () =>
            _read(latin1.encode(badDate.join('\r\n')), BankFileFormat.cfonb120),
        _refused(BankFileProblem.badDate, line: 2),
      );
    });
  });

  group('camt.052', () {
    final report = _bytes('camt052_report.xml');
    final statement = _bytes('camt053_statement.xml');

    test('is detected, and read as the statement it is', () {
      expect(detectBankFormat(report), BankFileFormat.camt052);
      final r = _read(report, BankFileFormat.camt052);
      final s = _read(statement, BankFileFormat.camt053);
      expect(r.format, BankFileFormat.camt052);
      expect(r.account, s.account);
      expect(
        [for (final l in r.lines) l.toJson()],
        [for (final l in s.lines) l.toJson()],
      );
      expect(
        (r.openingCents, r.closingCents),
        (s.openingCents, s.closingCents),
      );
    });

    test('a statement read as a report is refused', () {
      expect(
        () => _read(statement, BankFileFormat.camt052),
        _refused(BankFileProblem.malformed),
      );
    });
  });
}
