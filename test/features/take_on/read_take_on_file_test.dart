// SPDX-License-Identifier: AGPL-3.0-or-later
// test-inventory: pure rules -- what a person's own table becomes, and what is refused or named instead of guessed
//
// One table in every form a spreadsheet or an old system saves it, the numbers and words as people write them, and the
// files whose content would be lost or misread without anybody seeing it.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/take_on/domain/read_take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_words.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

const _french = TakeOnWords(
  locale: 'fr_FR',
  titles: {
    'key': 'Numéro', 'company': 'Société', 'country_code': 'Pays', 'postal_code': 'Code postal', 'name': 'Désignation', //
    'unit': 'Unité', 'price': 'Prix', 'vat_rate': 'TVA', 'barcode': 'Code-barres', 'item': 'Article', 'quantity': 'Quantité',
    'courtesy': 'Civilité', 'capacity': 'Qualité', 'unit_cost': 'Coût',
  },
  codes: {
    'country_code': {'FR': 'France', 'DE': 'Allemagne', 'CH': 'Suisse'},
    'unit': {'C62': 'pièce', 'KGM': 'kg', 'LTR': 'litre', 'BX': 'boîte', 'CT': 'boîte'},
    'courtesy': {'mrs': 'Madame', 'mr': 'Monsieur'},
    'capacity': {'business': 'Professionnel', 'consumer': 'Particulier'},
  },
);
const _german = TakeOnWords(locale: 'de_DE');
const _english = TakeOnWords(locale: 'en_GB');

/// Reads [text] as a CSV file in UTF-8.
TakeOnFile _csv(TakeOnKind kind, String text, {TakeOnWords words = _german}) =>
    readTakeOnFile(kind, 'a.csv', utf8.encode(text), words);

/// Reads a workbook with [rows].
TakeOnFile _xlsx(TakeOnKind kind, List<List<Object?>> rows, {TakeOnWords words = _german}) =>
    readTakeOnFile(kind, 'a.xlsx', buildXlsx([XlsxSheet(name: 'A', rows: rows)]), words);

/// The lines of [file] as the server gets them.
List<Map<String, String>> _rows(TakeOnFile file) => [for (final line in file.lines) line.toRow()];

/// The values of [column], line by line.
List<String?> _column(TakeOnFile file, String column) => [for (final line in file.lines) line.values[column]];

/// [text] in UTF-16 with its mark, as Excel saves "Unicode text".
List<int> _utf16(String text, {bool big = false}) => [
  for (final unit in [0xFEFF, ...text.codeUnits])
    if (big) ...[unit >> 8, unit & 0xFF] else ...[unit & 0xFF, unit >> 8],
];

/// A refusal of type [T], whose details are [value].
Matcher _refused<T extends TakeOnProblem>([Object? Function(T)? of, Object? value]) =>
    throwsA(of == null ? isA<T>() : isA<T>().having(of, 'details', value));

void main() {
  test('the kinds and their columns are the ones of the server', () {
    final sql = File('supabase/schema/functions/take_on_columns_v1.sql').readAsStringSync();
    final kinds = {
      for (final m in RegExp(r"when '(\w+)' then array\[([^\]]*)\]").allMatches(sql))
        m[1]!: [for (final c in RegExp(r"'(\w+)'").allMatches(m[2]!)) c[1]!],
    };
    expect({for (final kind in TakeOnKind.values) kind.wire: kind.columns}, kinds);
    expect([for (final kind in TakeOnKind.values) kind.keyColumn], ['key', 'key', 'key', 'item']);
  });

  group('one table in every form', () {
    const lines = [
      {'line': '2', 'key': '007', 'name': 'Café L’Étoile; 1 kg', 'unit': 'KGM', 'price': '1234.5', 'vat_rate': '5.5', 'barcode': '0012345678905'},
      {'line': '4', 'key': '8', 'name': 'Chaise "Lyon"', 'unit': 'C62', 'price': '12.5', 'vat_rate': '20'},
    ];
    const semicolons =
        'Numéro;Désignation;Unité;Prix;TVA;Code-barres\r\n007;"Café L’Étoile; 1 kg";kg;1 234,5;5,5 %;0012345678905\r\n'
        ';;;;;\r\n8;"Chaise ""Lyon""";Pièce;12,5;20;\r\n';
    const commas =
        'key,name,unit,price,vat_rate,barcode\n007,Café L’Étoile; 1 kg,KGM,"1,234.5",5.5,0012345678905\n\n'
        '8,"Chaise ""Lyon""",c62,12.5,20%,\n';
    final tabs = semicolons.replaceAll('; 1 kg', '|').replaceAll(';', '\t').replaceAll('|', '; 1 kg');

    test('a workbook, a CSV with ; and a decimal comma, one with , and a decimal point, UTF-16 and Windows-1252', () {
      final files = {
        'xlsx': buildXlsx([
          const XlsxSheet(
            name: 'Articles',
            rows: [
              ['Numéro', 'Désignation', 'Unité', 'Prix', 'TVA', 'Code-barres'],
              ['007', 'Café L’Étoile; 1 kg', 'kg', XlsxAmount(1234.5), 5.5, '0012345678905'],
              [null, null, '  '],
              ['8', 'Chaise "Lyon"', 'pièce', 12.5, 20],
            ],
          ),
        ]),
        ';': utf8.encode(semicolons),
        '; with a mark': [0xEF, 0xBB, 0xBF, ...utf8.encode(semicolons)],
        ',': utf8.encode(commas),
        'tab, UTF-16': _utf16(tabs),
        'UTF-16 the other way round': _utf16(semicolons, big: true),
        'Windows-1252': [for (final unit in semicolons.codeUnits) if (unit == 0x2019) 0x92 else unit],
      };
      for (final MapEntry(:key, :value) in files.entries) {
        final file = readTakeOnFile(TakeOnKind.items, 'articles', value, _french);
        expect(_rows(file), lines, reason: key);
        expect(file.notes, isEmpty, reason: key);
        expect(file.readByFormat, isEmpty, reason: key);
      }
    });

    test('the result names the kind, the file and the fingerprint of its bytes', () {
      final file = readTakeOnFile(TakeOnKind.stock, 'stock.csv', utf8.encode('item\n1\n'), _german);
      expect((file.kind, file.name), (TakeOnKind.stock, 'stock.csv'));
      // printf 'item\n1\n' | shasum -a 256
      expect(file.sha256, '05058d8d295f438dd5e349aa6673f6ba92909d6b89f995540b6cee8631d7f65a');
    });
  });

  group('the text', () {
    test('a first line sep= is obeyed and is no row of the table', () {
      final file = _csv(TakeOnKind.stock, 'sep=,\r\nitem,lot\r\n1,"a;b"\r\n');
      expect(_rows(file), [{'line': '2', 'item': '1', 'lot': 'a;b'}]);
      expect(_rows(_csv(TakeOnKind.stock, 'SEP=|\nitem|lot\n1|a;b,c')), [{'line': '2', 'item': '1', 'lot': 'a;b,c'}]);
    });

    test('a quoted line break does not move the row numbers, and blank rows count', () {
      final file = _csv(TakeOnKind.customers, '\nkey;company;street\n1;A;"Rue 1\r\nCour B"\n\n2;B;\n');
      expect(_rows(file), [
        {'line': '3', 'key': '1', 'company': 'A', 'street': 'Rue 1\nCour B'}, //
        {'line': '5', 'key': '2', 'company': 'B'},
      ]);
    });

    test('a quote inside a value is a sign for inches, and does not swallow the rows after it', () {
      final file = _csv(TakeOnKind.items, 'key;name;barcode\n1;Monitor 24";5\n2;Monitor 27";6\n');
      expect(_column(file, 'name'), ['Monitor 24"', 'Monitor 27"']);
      expect(_column(file, 'barcode'), ['5', '6']);
    });

    test('a quote that is never closed names the row in which it opens', () {
      expect(() => _csv(TakeOnKind.items, 'key;name\n1;"a\nb"\n2;"c\n3;d\n'), _refused<TakeOnOpenQuote>((p) => p.row, 3));
    });

    test('blanks around a value go, also those that do not break; ="007" is what programs write to keep a zero', () {
      final file = _csv(TakeOnKind.items, ' key ;\u{a0}Name\u{202f}\n\u{a0} 1\u{202f};  A  B \n="007";"=""008"""\n');
      expect(_column(file, 'key'), ['1', '007']);
      expect(_column(file, 'name'), ['A  B', '008']);
    });

    test('a file whose first column is called PK is a text, not a workbook', () {
      expect(() => _csv(TakeOnKind.items, 'PK;key\n1;2\n'), _refused<TakeOnHeadings>((p) => p.unknown.single.title, 'PK'));
    });

    test('letters of an alphabet before Windows are refused, not taken for others', () {
      final bytes = [...ascii.encode('key;company\n1;M'), 0x81, ...ascii.encode('ller\n')];
      expect(() => readTakeOnFile(TakeOnKind.customers, 'a.csv', bytes, _german), _refused<TakeOnUnknownLetters>());
    });

    test('a picture, a PDF, a web page called .xls, a Word file and an old workbook are no table', () {
      final pdf = [...ascii.encode('%PDF-1.7\n'), 0xE2, 0xE3, 0, 1, 2];
      for (final bytes in [[0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0], pdf, utf8.encode(' <html><table></table></html>')]) {
        expect(() => readTakeOnFile(TakeOnKind.items, 'a', bytes, _german), _refused<TakeOnNoTable>());
      }
      final old = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0, 0];
      expect(() => readTakeOnFile(TakeOnKind.items, 'a.xls', old, _german), _refused<TakeOnOldOrLocked>());
      final broken = buildXlsx(const [XlsxSheet(name: 'A', rows: [['key'], ['1']])]).sublist(0, 400);
      expect(() => readTakeOnFile(TakeOnKind.items, 'a.xlsx', broken, _german), _refused<TakeOnDamaged>());
    });

    test('more rows or bytes than the limits say', () {
      final bytes = utf8.encode('key;name\n1;a\n2;b\n');
      TakeOnFile read(XlsxReadLimits limits) => readTakeOnFile(TakeOnKind.items, 'a.csv', bytes, _german, limits: limits);
      expect(read(const XlsxReadLimits(rows: 3)).lines, hasLength(2));
      expect(() => read(const XlsxReadLimits(rows: 2)), _refused<TakeOnTooLarge>());
      expect(() => read(const XlsxReadLimits(columns: 1)), _refused<TakeOnTooLarge>());
      expect(() => read(const XlsxReadLimits(unpackedBytes: 5)), _refused<TakeOnTooLarge>());
    });
  });

  group('the headings', () {
    test('all that is wrong with them is named at once: unknown, without a title, twice, and the key that is missing', () {
      String names(List<TakeOnColumn> columns) => [for (final c in columns) '${c.letter} ${c.title}'].join('/');
      Object? details(TakeOnHeadings p) => (p.row, names(p.unknown), names(p.repeated), p.missing);
      expect(
        () => _csv(TakeOnKind.items, 'Désignation;Couleur;name;;Prix;Taille;\n1;2;3;4;5;6;\n', words: _french),
        _refused<TakeOnHeadings>(details, (1, 'B Couleur/D /F Taille', 'C name', 'Numéro')),
      );
      expect(
        () => _csv(TakeOnKind.stock, '# stock\nQuantité\n5\n', words: _french),
        _refused<TakeOnHeadings>(details, (2, '', '', 'Article')),
      );
    });

    test('a column without a title and without a value is none', () {
      expect(_rows(_csv(TakeOnKind.stock, 'item;;lot;;\n1;;a;;\n')), [{'line': '2', 'item': '1', 'lot': 'a'}]);
    });

    test('notes are not read and their rows are named, also above the headings', () {
      final file = _xlsx(TakeOnKind.items, [
        ['# Fill in one row per item'],
        ['key', 'name'],
        ['# required', 'as on the invoice'],
        ['#1', 'Chair'],
      ]);
      expect(file.notes, [1, 3]);
      expect(_rows(file), [{'line': '4', 'key': '#1', 'name': 'Chair'}]);
    });

    test('a second row of headings under the first is no line', () {
      final file = _csv(TakeOnKind.items, 'key;name\nNuméro;Désignation\n1;name\n', words: _french);
      expect(file.notes, [2]);
      expect(_rows(file), [{'line': '3', 'key': '1', 'name': 'name'}]);
    });

    test('a file without a line of data is empty, and says which other sheets hold something', () {
      for (final text in ['', '\n\n', '# a note\n', 'key;name\n', 'key;name\n;\n# note;\n']) {
        expect(() => _csv(TakeOnKind.items, text), _refused<TakeOnEmpty>(), reason: text);
      }
      final book = buildXlsx(const [XlsxSheet(name: 'A', rows: []), XlsxSheet(name: 'Items', rows: [['key'], ['1']])]);
      expect(
        () => readTakeOnFile(TakeOnKind.items, 'a.xlsx', book, _german),
        _refused<TakeOnEmpty>((p) => p.otherSheets.join(), 'Items'),
      );
    });

    test('the sheets that were not read are named beside the lines', () {
      final book = buildXlsx(const [XlsxSheet(name: 'A', rows: [['key'], ['1']]), XlsxSheet(name: 'B', rows: [['x']])]);
      expect(readTakeOnFile(TakeOnKind.items, 'a.xlsx', book, _german).otherSheets, ['B']);
    });
  });

  group('the numbers', () {
    /// The items of a file whose prices are [typed].
    TakeOnFile prices(List<String> typed, {TakeOnWords words = _german}) =>
        _csv(TakeOnKind.items, 'key;price\n${[for (final (i, t) in typed.indexed) '$i;$t'].join('\n')}\n', words: words);

    test('one number that can be read in one way decides for all of them', () {
      expect(_column(prices(['1.234', '12,5'], words: _english), 'price'), ['1234', '12.5']);
      expect(_column(prices(['1,234', '12.5']), 'price'), ['1234', '12.5']);
      expect(_column(prices(['1.234', '1.234,50'], words: _english), 'price'), ['1234', '1234.50']);
      expect(_column(prices(['1.234', '1.234.567'], words: _english), 'price'), ['1234', '1234567']);
      final columns = _csv(TakeOnKind.stock, 'item;quantity;unit_cost\n1;1.234;0,5\n', words: _english);
      expect(_rows(columns), [{'line': '2', 'item': '1', 'quantity': '1234', 'unit_cost': '0.5'}]);
      expect(columns.readByFormat, isEmpty);
    });

    test("when none can, the person's own format decides, and the result names the cells", () {
      final german = prices(['1.234']);
      expect(_column(german, 'price'), ['1234']);
      expect([for (final c in german.readByFormat) (c.row, c.title, c.text)], [(2, 'price', '1.234')]);
      expect(_column(prices(['1.234'], words: _english), 'price'), ['1.234']);
      expect(_column(prices(['1.234'], words: _french), 'price'), ['1.234'], reason: 'a French point does not group');
    });

    test('0,125 is an eighth in every format, never 125', () {
      expect(_column(prices(['0,125'], words: _english), 'price'), ['0.125']);
      expect(_column(prices(['0.125']), 'price'), ['0.125']);
    });

    test('both signs in one file: each number is itself, but one that could be either refuses the file', () {
      expect(_column(prices(['12.5', '12,5']), 'price'), ['12.5', '12.5']);
      expect(
        () => prices(['12.5', '12,5', '1.234']),
        _refused<TakeOnMixedDecimals>((p) => (p.points.single.row, p.commas.single.row, p.open.single.row), (2, 3, 4)),
      );
    });

    test('a number cell is taken as it is, whatever the texts beside it say', () {
      final file = _xlsx(TakeOnKind.stock, [
        ['item', 'quantity', 'unit_cost'],
        [1042, 1.234, '12,5'],
        ['2', 3, 19.989999999999998],
      ]);
      expect(_column(file, 'item'), ['1042', '2']);
      expect(_column(file, 'quantity'), ['1.234', '3']);
      expect(_column(file, 'unit_cost'), ['12.5', '19.99']);
    });

    test('a value that is no number goes as it was typed', () {
      expect(_column(prices(['about 5', '-5', '12,50 €', '1.23.4', ',5', '5,', '007']), 'price'), [
        'about 5', '-5', '12,50 €', '1.23.4', '0.5', '5', '7', //
      ]);
    });

    test('a rate loses its percent sign, a price keeps it', () {
      final file = _csv(TakeOnKind.items, 'key;price;vat_rate\n1;20%;20 %\n2;1;5,5%\n');
      expect(_column(file, 'vat_rate'), ['20', '5.5']);
      expect(_column(file, 'price'), ['20%', '1']);
    });

    test('a number the spreadsheet took for a date goes as the date, which the server refuses, not as 46154', () {
      final file = _xlsx(TakeOnKind.stock, [
        ['item', 'quantity', 'lot'],
        ['1', XlsxDate(DateTime.utc(2026, 5, 12)), XlsxDate(DateTime.utc(2027, 1, 31))],
        ['2', 1, DateTime.utc(2026, 5, 12, 9, 30)],
      ]);
      expect(_column(file, 'quantity'), ['2026-05-12', '1']);
      expect(_column(file, 'lot'), ['2027-01-31', '2026-05-12 09:30']);
    });
  });

  group('the words', () {
    test('country, unit, courtesy and capacity are their code or the word of the app, whatever the capitals', () {
      final file = _csv(
        TakeOnKind.customers,
        'NUMÉRO;société;Pays;Civilité;Qualité\n1;A;france;MADAME;Professionnel\n2;B;de;mr;consumer\n3;C;Atlantis;Dr;?\n',
        words: _french,
      );
      expect(_column(file, 'country_code'), ['FR', 'DE', 'Atlantis']);
      expect(_column(file, 'courtesy'), ['mrs', 'mr', 'Dr']);
      expect(_column(file, 'capacity'), ['business', 'consumer', '?']);
    });

    test('a word two units share is not guessed', () {
      final file = _csv(TakeOnKind.items, 'key;unit\n1;boîte\n2;BX\n3;Pièce\n', words: _french);
      expect(_column(file, 'unit'), ['boîte', 'BX', 'C62']);
    });
  });

  group('what would be lost without anybody seeing it', () {
    test('a postal code and a barcode keep their zero when the cell is text', () {
      final file = _xlsx(TakeOnKind.customers, [
        ['key', 'postal_code', 'legal_id'],
        ['0001', '01067', '00042'],
      ]);
      expect(_rows(file), [{'line': '2', 'key': '0001', 'postal_code': '01067', 'legal_id': '00042'}]);
    });

    test('a formula that went wrong or has no result is never a name', () {
      expect(
        () => _csv(TakeOnKind.items, 'key;name;price\n1;#NV;2\n2;#BEZUG!;2\n3;#3!;#N/A\n'),
        _refused<TakeOnLostCells>((p) => [for (final (c, why) in p.cells) (c.row, why)], [
          (2, TakeOnCellProblem.error), (3, TakeOnCellProblem.error), //
        ]),
      );
      expect(_column(_csv(TakeOnKind.items, 'key;price\n1;#N/A\n'), 'price'), ['#N/A'], reason: 'the server names it');
    });

    test('a barcode the spreadsheet cut or wrote with an exponent refuses the file and names the cells', () {
      List<Object?> details(TakeOnLostCells p) => [for (final (c, why) in p.cells) (c.row, c.title, c.text, why)];
      expect(
        () => _csv(TakeOnKind.items, 'key;Code-barres\n1;4,00638E+12\n2;4006381333931\n3;4.1E+13\n', words: _french),
        _refused<TakeOnLostCells>(details, [
          (2, 'Code-barres', '4,00638E+12', TakeOnCellProblem.digitsLost),
          (4, 'Code-barres', '4.1E+13', TakeOnCellProblem.digitsLost),
        ]),
      );
      expect(
        () => _xlsx(TakeOnKind.items, [['key', 'barcode'], [1, 123456789012345678]]),
        _refused<TakeOnLostCells>(details, [(2, 'barcode', '123456789012346000', TakeOnCellProblem.digitsLost)]),
      );
      expect(_column(_xlsx(TakeOnKind.items, [['key', 'barcode'], [1, 4006381333931]]), 'barcode'), ['4006381333931']);
    });
  });
}
