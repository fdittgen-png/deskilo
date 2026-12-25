// SPDX-License-Identifier: AGPL-3.0-or-later
// test-inventory: pure rules — a French bank's OFX export read whole
//
// #5067 -- a French bank's OFX 1.02 export (synthetic: invented account, names and amounts, the structure of a real
// one): declared CHARSET:1252 with an accented label, the account named by the RIB's three parts, the bank's whole
// label in NAME (no MEMO) and a ledger balance as of the last day. It is read whole: the IBAN, each line's kind,
// counterparty and full label, and the opening balance derived from the closing one.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/text/windows1252.dart';
import 'package:deskilo/features/money/domain/bank/bank_file.dart';
import 'package:deskilo/features/money/domain/bank/bank_label_kinds.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/bank_values.dart';
import 'package:deskilo_jurisdiction_fr/deskilo_jurisdiction_fr.dart';
import 'package:flutter_test/flutter_test.dart';

const _limits = BankFileLimits(maxBytes: 1 << 20, maxLines: 100);

List<int> _bytes() =>
    File('test/features/money/fixtures/bank/ofx_french_1252.ofx')
        .readAsBytesSync();

BankStatement _read(List<int> bytes) =>
    parseBankFile(bytes, format: BankFileFormat.ofx, limits: _limits);

void main() {
  test('the file is detected as OFX and read whole: the IBAN of its RIB, the currency, both balances', () {
    final bytes = _bytes();
    expect(detectBankFormat(bytes), BankFileFormat.ofx);
    final s = _read(bytes);
    // computed apart: key 97 - (89 x 99999 + 15 x 1 + 3 x 12345678901) mod 97 = 52; IBAN check digits 76
    expect(s.account, 'FR7699999000011234567890152');
    expect(s.currency, 'EUR');
    expect(s.lines, hasLength(9));
    expect(s.closingCents, 685560);
    expect(s.openingCents, isNull, reason: 'the file states none');
    expect(
      s.derivedOpeningCents,
      500000,
      reason: 'the closing balance minus the nine movements',
    );
  });

  test('an accented label in Windows-1252 is read, not refused', () {
    final transfer = _read(_bytes()).lines[1];
    expect(transfer.counterpartyName, 'MARIE DUPRÉ LOYER AVR');
    expect(transfer.remittance, 'VIR INST MARIE DUPRÉ LOYER AVR');
  });

  test('each label: its kind from the prefix, the counterparty after it, the label whole as the remittance', () {
    final lines = _read(_bytes()).lines;
    expect(
      [for (final l in lines) l.kind],
      [
        BankLineKind.directDebit,
        BankLineKind.instantTransfer,
        BankLineKind.instantTransfer,
        BankLineKind.transfer,
        null,
        BankLineKind.returnedDirectDebit,
        null,
        null,
        null,
      ],
    );
    expect(
      lines[2].counterpartyName,
      'ATELIER LUMI F-2026-004',
      reason: 'a label cut at 32 characters',
    );
    expect(lines[2].remittance, 'VIR INST ATELIER LUMI F-2026-004');
    // a label of no known prefix (FACT, AVOIR, MULTI, a single letter) is never refused: it stays the counterparty
    // and, whole, the remittance
    for (final l in [lines[4], lines[6], lines[7], lines[8]]) {
      expect(l.remittance, l.counterpartyName);
      expect(l.remittance, isNotEmpty);
    }
    expect(lines[8].counterpartyName, 'F COTISATION ANNUELLE 2026');
    expect([for (final l in lines) l.transactionId.length], everyElement(10));
    expect(lines.first.amountCents, -4590, reason: 'a point radix');
    expect(
      lines[5].amountCents,
      8900,
      reason: 'a returned direct debit gives the money back',
    );
  });

  test('a second read gives the same statement', () {
    final a = _read(_bytes());
    final b = _read(_bytes());
    expect(
      [for (final l in b.lines) l.toJson()],
      [for (final l in a.lines) l.toJson()],
    );
  });

  test('a file that is not an OFX statement is refused whole, with its problem named', () {
    final broken = latin1
        .decode(_bytes())
        .replaceFirst('<STMTRS>', '<NOPE>')
        .replaceFirst('</STMTRS>', '</NOPE>');
    expect(
      () => _read(windows1252Bytes(broken)),
      throwsA(
        isA<BankFileException>().having(
          (e) => e.problem,
          'problem',
          BankFileProblem.malformed,
        ),
      ),
    );
    final badAmount = latin1
        .decode(_bytes())
        .replaceFirst('<TRNAMT>-45.90', '<TRNAMT>-45.9x');
    expect(
      () => _read(windows1252Bytes(badAmount)),
      throwsA(
        isA<BankFileException>()
            .having((e) => e.problem, 'problem', BankFileProblem.badAmount)
            .having((e) => e.line, 'line', 1),
      ),
    );
  });

  group('the charset an OFX declares', () {
    test('1252: the euro sign and typographic quotes of 0x80-0x9F', () {
      expect(windows1252Text([0x80, 0x20, 0x92, 0xC9]), '€ ’É');
    });

    test(
      'none declared: UTF-8, and a file that is not UTF-8 read as Windows-1252',
      () {
        expect(ofxText(utf8.encode('<OFX>DUPRÉ')), '<OFX>DUPRÉ');
        expect(ofxText([...ascii.encode('<OFX>DUPR'), 0xC9]), '<OFX>DUPRÉ');
      },
    );
  });

  group('#5136 — a file that declares a legacy charset and is written in UTF-8', () {
    const header = 'OFXHEADER:100\nDATA:OFXSGML\nVERSION:102\nENCODING:USASCII\nCHARSET:1252\n\n';

    test('is read as the UTF-8 it is: an accent stays one letter', () {
      expect(ofxText(utf8.encode('$header<OFX>RENÉE LEFÈVRE €')), endsWith('<OFX>RENÉE LEFÈVRE €'));
      expect(
        ofxText(utf8.encode('<?xml version="1.0" encoding="windows-1252"?><OFX>CÔTÉ')),
        endsWith('<OFX>CÔTÉ'),
      );
      expect(ofxText(utf8.encode('OFXHEADER:100\nCHARSET:ISO-8859-1\n\n<OFX>CÔTÉ')), endsWith('<OFX>CÔTÉ'));
    });

    test('a file truly in the charset it declares is still read in it', () {
      expect(ofxText(latin1.encode('$header<OFX>RENÉE LEFÈVRE')), endsWith('<OFX>RENÉE LEFÈVRE'));
      expect(ofxText([...ascii.encode('$header<OFX>'), 0x80, 0x20, 0xC9]), endsWith('<OFX>€ É'));
      expect(ofxText(ascii.encode('$header<OFX>PLAIN')), endsWith('<OFX>PLAIN'));
    });
  });

  group('a French RIB', () {
    test(
      'its key and IBAN; an account carrying its key must carry the right one',
      () {
        expect(ribKey('99999', '00001', '12345678901'), '52');
        expect(
          frenchIbanOf(bank: '99999', branch: '00001', account: '12345678901'),
          'FR7699999000011234567890152',
        );
        expect(
          frenchIbanOf(
            bank: '99999',
            branch: '00001',
            account: '1234567890152',
          ),
          'FR7699999000011234567890152',
        );
        expect(
          frenchIbanOf(
            bank: '99999',
            branch: '00001',
            account: '1234567890153',
          ),
          isNull,
        );
      },
    );

    test('letters of the account read as their RIB digit', () {
      // A -> 1: the same key as the account with 1 in its place
      expect(
        ribKey('99999', '00001', '0000A000001'),
        ribKey('99999', '00001', '00001000001'),
      );
    });

    test('other shapes keep today\'s reading', () {
      expect(
        frenchIbanOf(bank: '121000248', branch: '', account: '000123456789'),
        isNull,
      );
      expect(
        frenchIbanOf(bank: '99999', branch: '0001', account: '12345678901'),
        isNull,
      );
    });
  });

  test('a label of another country is not read with the French prefixes', () {
    expect(splitBankLabel('VIR INST MARIE', 'DE'), isNull);
    expect(
      splitBankLabel('VIREMENTS', 'FR')?.kind,
      isNull,
      reason: 'a prefix is a whole word',
    );
    expect(splitBankLabel('cb  boulangerie', 'FR'), (
      kind: BankLineKind.card,
      counterparty: 'boulangerie',
    ));
  });
}

List<int> windows1252Bytes(String text) => latin1.encode(text);
