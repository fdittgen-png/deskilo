// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2385 — the one CSV cell writer. Every export quotes through it, so
// the formula-injection guard and the control-character cleaning hold
// for the audit trail, Sage, DATEV and the registers as they did for the
// accountant CSV alone.
import 'package:deskilo/core/text/csv.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('csvCell', () {
    test('RFC 4180 doubles a quote', () {
      expect(csvCell('Ana "AM"'), '"Ana ""AM"""');
    });

    test('Sage and DATEV turn a quote into an apostrophe', () {
      expect(csvCell('Ana "AM"', dialect: CsvDialect.sage), "\"Ana 'AM'\"");
      expect(csvCell('Ana "AM"', dialect: CsvDialect.datev), "\"Ana 'AM'\"");
    });

    test('control characters become one space in every dialect', () {
      for (final dialect in CsvDialect.values) {
        expect(csvCell('a\r\n\tb', dialect: dialect), '"a b"');
      }
    });

    test('DATEV also drops its separator and trims', () {
      expect(csvCell(' a;b ', dialect: CsvDialect.datev), '"a b"');
    });

    test('a formula start is defused with an apostrophe in every dialect', () {
      for (final dialect in CsvDialect.values) {
        for (final start in ['=', '+', '-', '@']) {
          expect(
            csvCell('${start}SUM(A1)', dialect: dialect),
            startsWith('"\''),
            reason: '$dialect $start',
          );
        }
      }
    });

    test('empty is nothing, or "" when the file quotes every text column', () {
      expect(csvCell(null), '');
      expect(csvCell(''), '');
      expect(csvCell('', quoteEmpty: true), '""');
    });

    test('maxLength cuts with an ellipsis', () {
      expect(csvCell('abcdef', maxLength: 4), '"abc…"');
    });
  });

  group('percentText', () {
    test('a whole rate has no decimals; a fractional one is as written', () {
      expect(percentText(20), '20');
      expect(percentText(5.5), '5.5');
      expect(percentText(5.5, decimalSeparator: ','), '5,5');
      expect(
        percentText(8.25, decimalSeparator: ',', fractionDigits: 1),
        '8,3',
      );
    });
  });

  group('csvRecords', () {
    /// Each record of [text] as its number, its line and its cells.
    List<(int, int, String)> read(String text, {bool quotesAnywhere = false}) => [
      for (final r in csvRecords(text, ';', quotesAnywhere: quotesAnywhere)) (r.number, r.line, r.cells.join('|')),
    ];

    test('a record knows its number and the line it starts on, blank ones counted', () {
      expect(read('a;b\r\n"x\ny";2\n\n;3'), [(1, 1, 'a|b'), (2, 2, 'x\ny|2'), (3, 4, ''), (4, 5, '|3')]);
    });

    test('a quote opens at the start of a value, or anywhere for a caller that says so', () {
      expect(read('24";a\n"""b""";""\n'), [(1, 1, '24"|a'), (2, 2, '"b"|')]);
      expect(read('N"a;b"\n', quotesAnywhere: true), [(1, 1, 'Na;b')]);
    });

    test('a quote that is never closed names its record and its line, after the records before it', () {
      final seen = <int>[];
      expect(
        () => csvRecords('"a\nb"\n"c\n', ';').forEach((r) => seen.add(r.number)),
        throwsA(isA<CsvOpenQuote>().having((e) => (e.record, e.line), 'place', (2, 3))),
      );
      expect(seen, [1]);
    });
  });
}
