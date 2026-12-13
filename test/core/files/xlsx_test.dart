// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The XLSX writer (#395) is proven by UNZIPPING its own output — the same
// bar a spreadsheet reader applies — not by trusting the strings it was
// built from.

import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

Archive _unzip(List<int> bytes) => ZipDecoder().decodeBytes(bytes);

String _part(Archive archive, String path) {
  final file = archive.findFile(path);
  expect(file, isNotNull, reason: 'workbook part missing: $path');
  return utf8.decode(file!.content as List<int>);
}

void main() {
  final bytes = buildXlsx([
    XlsxSheet(name: 'Reservations', rows: [
      ['id', 'member', 'amount', 'starts_at', 'attended'],
      ['res-1', 'Flo & Co <3', 42.5, DateTime.utc(2026, 5, 13, 9), true],
    ]),
    const XlsxSheet(name: 'A[very]:long*sheet?name/that\\overflows31',
        rows: [
          ['only']
        ]),
  ]);

  test('the output is a real ZIP carrying every required workbook part',
      () {
    // PK magic first — a spreadsheet reader checks nothing else before
    // giving up.
    expect(bytes.sublist(0, 2), [0x50, 0x4B]);
    final archive = _unzip(bytes);
    for (final part in [
      '[Content_Types].xml',
      '_rels/.rels',
      'xl/workbook.xml',
      'xl/_rels/workbook.xml.rels',
      'xl/styles.xml',
      'xl/worksheets/sheet1.xml',
      'xl/worksheets/sheet2.xml',
    ]) {
      expect(archive.findFile(part), isNotNull, reason: 'missing $part');
    }
  });

  test('cells round-trip: text is XML-escaped, numbers stay numeric, '
      'dates and booleans are real ones (#2861)', () {
    final sheet = _part(_unzip(bytes), 'xl/worksheets/sheet1.xml');
    expect(sheet, contains('Flo &amp; Co &lt;3'),
        reason: 'unescaped & or < breaks the whole part');
    expect(sheet, contains('<c r="C2"><v>42.5</v></c>'),
        reason: 'numbers must be native cells so Excel can sum them');
    // 13 May 2026 09:00 is day 46155 plus 9/24 since Excel's epoch, at the
    // wall-clock time the cell carries: 09:00 reads 09:00.
    expect(sheet, contains('<c r="D2" s="2"><v>46155.375</v></c>'));
    expect(sheet, contains('<c r="E2" t="b"><v>1</v></c>'));
  });

  test('every sheet has a frozen, filtered, bold header and sized columns '
      '(#2861)', () {
    final archive = _unzip(bytes);
    for (final part in ['xl/worksheets/sheet1.xml', 'xl/worksheets/sheet2.xml']) {
      final sheet = _part(archive, part);
      expect(sheet, contains('state="frozen"'), reason: part);
      expect(sheet, contains('<autoFilter ref="A1:'), reason: part);
      expect(sheet, contains('customWidth="1"'), reason: part);
      expect(sheet, contains('s="1" t="inlineStr"'), reason: '$part header');
    }
    expect(_part(archive, 'xl/worksheets/sheet1.xml'),
        contains('<autoFilter ref="A1:E2"/>'));
    expect(_part(archive, 'xl/workbook.xml'),
        contains(r"'Reservations'!$A$1:$E$2"));
  });

  test('a day and an amount carry their own formats (#2861)', () {
    final sheet = _part(
        _unzip(buildXlsx([
          XlsxSheet(name: 'S', rows: [
            ['day', 'amount'],
            [XlsxDate(DateTime(2026, 1, 2)), const XlsxAmount(12.5)],
          ]),
        ])),
        'xl/worksheets/sheet1.xml');
    expect(sheet, contains('<c r="A2" s="3"><v>46024.0</v></c>'));
    expect(sheet, contains('<c r="B2" s="4"><v>12.5</v></c>'));
  });

  test('sheet names are sanitised to what Excel accepts — forbidden '
      'characters and the 31-char cap would make the file unopenable',
      () {
    final workbook = _part(_unzip(bytes), 'xl/workbook.xml');
    expect(workbook, contains('name="Reservations"'));
    final name = RegExp('name="([^"]+)" sheetId="2"')
        .firstMatch(workbook)!
        .group(1)!;
    expect(name.length, lessThanOrEqualTo(31));
    expect(name, isNot(matches(RegExp(r'[\[\]:*?/\\]'))));
  });

  test('every sheet is declared in the content types and wired through '
      'the workbook relationships', () {
    final archive = _unzip(bytes);
    final types = _part(archive, '[Content_Types].xml');
    expect(types, contains('/xl/worksheets/sheet2.xml'));
    final rels = _part(archive, 'xl/_rels/workbook.xml.rels');
    expect(rels, contains('Target="worksheets/sheet2.xml"'));
  });

  test('a totals row sums every amount column with SUBTOTAL, one row '
      'below the filtered data (#2861)', () {
    final archive = _unzip(buildXlsx([
      const XlsxSheet(
        name: 'Payments',
        totals: 'Total',
        rows: [
          ['state', 'amount', 'note'],
          ['confirmed', XlsxAmount(10.1), 'a'],
          ['pending', XlsxAmount(0.2), null],
          ['confirmed', null, 'c'],
        ],
      ),
      const XlsxSheet(name: 'Plain', rows: [
        ['name'],
        ['x'],
      ]),
    ]));
    final sheet = _part(archive, 'xl/worksheets/sheet1.xml');
    // The filter covers the header and the data only.
    expect(sheet, contains('<autoFilter ref="A1:C4"/>'));
    expect(sheet, contains('<row r="6">'));
    expect(sheet, contains('<c r="A6" s="5" t="inlineStr">'));
    expect(
      sheet,
      contains('<c r="B6" s="6"><f>SUBTOTAL(109,B2:B4)</f><v>10.3</v></c>'),
    );
    expect(sheet, isNot(contains('C6')), reason: 'a text column sums nothing');
    expect(
      _part(archive, 'xl/worksheets/sheet2.xml'),
      isNot(contains('SUBTOTAL')),
      reason: 'a sheet without a totals label has no totals row',
    );
    expect(_part(archive, 'xl/workbook.xml'), contains('fullCalcOnLoad="1"'));
  });

  group('#4938 -- an amount shows its currency\'s decimals', () {
    Archive book(List<Object?> amounts) => _unzip(buildXlsx([
          XlsxSheet(name: 'S', totals: 'Total', rows: [
            ['what', 'amount'],
            for (final a in amounts) ['x', a],
          ]),
        ]));
    test('a workbook of two-decimal amounts is as it always was', () {
      final styles = _part(book([const XlsxAmount(12.5)]), 'xl/styles.xml');
      expect(styles, contains('<cellXfs count="7">'));
      expect(styles, isNot(contains('#,##0.000')));
    });
    test('a yen amount has no decimals, a dinar amount three, their totals alike', () {
      final yen = book([const XlsxAmount(1500, digits: 0)]);
      expect(_part(yen, 'xl/worksheets/sheet1.xml'), contains('<c r="B2" s="7"><v>1500</v></c>'));
      expect(_part(yen, 'xl/worksheets/sheet1.xml'), contains('s="8"><f>SUBTOTAL'));
      final dinar = book([const XlsxAmount(1.25, digits: 3)]);
      expect(_part(dinar, 'xl/worksheets/sheet1.xml'), contains('<c r="B2" s="9"><v>1.25</v></c>'));
      expect(_part(dinar, 'xl/worksheets/sheet1.xml'), contains('s="10"><f>SUBTOTAL'));
      final styles = _part(dinar, 'xl/styles.xml');
      expect(styles, contains('<cellXfs count="11">'));
      expect(styles, contains('formatCode="#,##0.000"'));
    });
  });
}
