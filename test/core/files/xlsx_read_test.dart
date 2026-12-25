// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The XLSX reader against workbooks built here from their XML parts, the way Excel, LibreOffice and small export
// libraries write them, and against what the project's own writer makes.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

/// A zip with [parts], each a text or bytes.
Uint8List _zip(Map<String, Object> parts) {
  final archive = Archive();
  for (final MapEntry(:key, :value) in parts.entries) {
    final bytes = value is String ? utf8.encode(value) : value as List<int>;
    archive.addFile(ArchiveFile(key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// [zip] with its parts stored as they are, so that a test can change one byte of a part.
Uint8List _stored(List<int> zip) {
  final out = Archive();
  for (final file in ZipDecoder().decodeBytes(zip).files) {
    out.addFile(ArchiveFile(file.name, file.content.length, file.content)..compression = CompressionType.none);
  }
  return Uint8List.fromList(ZipEncoder().encode(out));
}

const _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// The relationships of a workbook: each entry an id, a type and a target.
String _rels(List<(String, String, String)> entries) {
  final all = [for (final (id, type, target) in entries) '<Relationship Id="$id" Type="$_rel/$type" Target="$target"/>'];
  return '<Relationships>${all.join()}</Relationships>';
}

/// A sheet part around [rows].
String _sheet(String rows) => '<worksheet><sheetData>$rows</sheetData></worksheet>';

/// A workbook of one sheet with [rows], its [shared] strings and its [styles].
Uint8List _book(String rows, {String? shared, String? styles, String workbookPr = ''}) => _zip({
  'xl/workbook.xml': '<workbook>$workbookPr<sheets><sheet name="One" sheetId="1" r:id="rId1"/></sheets></workbook>',
  'xl/_rels/workbook.xml.rels': _rels([
    ('rId1', 'worksheet', 'worksheets/sheet1.xml'),
    if (shared != null) ('rId2', 'sharedStrings', 'sharedStrings.xml'),
    if (styles != null) ('rId3', 'styles', 'styles.xml'),
  ]),
  'xl/worksheets/sheet1.xml': _sheet(rows),
  'xl/sharedStrings.xml': ?shared,
  'xl/styles.xml': ?styles,
});

/// Styles with one cell format per number format: an id of Excel's own, or a code of the workbook's.
String _styles(List<Object> formats) {
  final own = StringBuffer();
  final xfs = StringBuffer();
  for (final (i, format) in formats.indexed) {
    if (format is String) own.write('<numFmt numFmtId="${200 + i}" formatCode="${format.replaceAll('"', '&quot;')}"/>');
    xfs.write('<xf numFmtId="${format is String ? 200 + i : format}"/>');
  }
  return '<styleSheet><numFmts>$own</numFmts><cellStyleXfs><xf numFmtId="9"/></cellStyleXfs>'
      '<cellXfs>$xfs</cellXfs></styleSheet>';
}

/// The rows of [table] as number, then column, then text.
Map<int, Map<int, String>> _texts(XlsxTable table) => {
  for (final row in table.rows) row.number: {for (final MapEntry(:key, :value) in row.cells.entries) key: value.text},
};

/// What a workbook reads whose one row has [cells].
List<XlsxCell> _cells(String cells, {String? shared, String? styles, String workbookPr = ''}) {
  final bytes = _book('<row r="1">$cells</row>', shared: shared, styles: styles, workbookPr: workbookPr);
  return [...?readXlsx(bytes).rows.firstOrNull?.cells.values];
}

/// The text of one number cell in the first of the [styles].
String? _number(String value, {String? styles}) =>
    _cells('<c r="A1" s="0"><v>$value</v></c>', styles: styles).firstOrNull?.text;

Matcher _refusal(XlsxReadProblem problem) =>
    throwsA(isA<XlsxReadException>().having((e) => e.problem, 'problem', problem));

void main() {
  group('the sheet', () {
    test('it is the first visible one by the order of the workbook, never the one named sheet1.xml', () {
      final table = readXlsx(
        _zip({
          'xl/workbook.xml':
              '<workbook><sheets><sheet name="Hidden" state="hidden" r:id="a"/><sheet name="Lists" state="veryHidden" r:id="b"/>'
              '<sheet name="Chart" r:id="c"/><sheet name="Customers" r:id="d"/><sheet name="Later" r:id="e"/>'
              '<sheet name="Blank" r:id="f"/></sheets></workbook>',
          'xl/_rels/workbook.xml.rels': _rels([
            ('a', 'worksheet', 'worksheets/sheet1.xml'),
            ('b', 'worksheet', 'worksheets/sheet2.xml'),
            ('c', 'chartsheet', 'chartsheets/sheet1.xml'),
            ('d', 'worksheet', '/xl/worksheets/sheet7.xml'),
            ('e', 'worksheet', './worksheets/../worksheets/sheet3.xml'),
            ('f', 'worksheet', 'worksheets/sheet4.xml'),
          ]),
          for (final (n, text) in [(1, 'hidden'), (2, 'lists'), (7, 'right'), (3, 'later')])
            'xl/worksheets/sheet$n.xml': _sheet('<row r="1"><c r="A1" t="inlineStr"><is><t>$text</t></is></c></row>'),
          'xl/worksheets/sheet4.xml': _sheet('<row r="1"><c r="A1" s="3"/></row>'),
        }),
      );
      expect(table.name, 'Customers');
      expect(_texts(table), {1: {0: 'right'}});
      expect(table.otherSheets, ['Later'], reason: 'a visible sheet with content is named, an empty or hidden one is not');
    });

    test('the workbook part is the one the package names', () {
      final table = readXlsx(
        _zip({
          '_rels/.rels': _rels([('r', 'officeDocument', 'xl/workbook2.xml')]),
          'xl/workbook2.xml': '<workbook><sheets><sheet name="A" r:id="a"/></sheets></workbook>',
          'xl/_rels/workbook2.xml.rels': _rels([('a', 'worksheet', 'worksheets/s.xml')]),
          'xl/worksheets/s.xml': _sheet('<row><c><v>1</v></c></row>'),
        }),
      );
      expect(_texts(table), {1: {0: '1'}});
    });

    test('names of elements are matched without their prefix', () {
      final table = readXlsx(
        _zip({
          'xl/workbook.xml': '<x:workbook><x:sheets><x:sheet name="A" rel:id="a"/></x:sheets></x:workbook>',
          'xl/_rels/workbook.xml.rels':
              '<p:Relationships><p:Relationship Id="a" Type="$_rel/worksheet" Target="worksheets/s.xml"/>'
              '<p:Relationship Id="b" Type="$_rel/sharedStrings" Target="ss.xml"/></p:Relationships>',
          'xl/ss.xml': '<x:sst><x:si><x:t>shared</x:t></x:si></x:sst>',
          'xl/worksheets/s.xml':
              '<x:worksheet><x:sheetData><x:row r="2"><x:c r="B2" t="s"><x:v>0</x:v></x:c></x:row></x:sheetData></x:worksheet>',
        }),
      );
      expect(_texts(table), {2: {1: 'shared'}});
    });

    test('gaps keep their numbers, and rows and cells without content are left out', () {
      final table = readXlsx(
        _book(
          '<row r="3"><c r="B3"><v>1</v></c><c r="C3" s="1"/><c r="AB3"><v>2</v></c></row>'
          '<row r="4" s="2" customFormat="1"/><row r="5"><c r="A5" s="2"/><c r="B5" t="inlineStr"><is><t></t></is></c></row>'
          '<row r="9"><c r="A9"><v>3</v></c></row>',
        ),
      );
      expect(_texts(table), {3: {1: '1', 27: '2'}, 9: {0: '3'}});
    });

    test('a writer that leaves the numbers out counts on from the row or the cell before', () {
      final table = readXlsx(
        _book(
          '<row><c><v>1</v></c><c><v>2</v></c></row><row r="5"><c r="C5"><v>3</v></c><c><v>4</v></c></row>'
          '<row><c/><c><v>5</v></c></row>',
        ),
      );
      expect(_texts(table), {1: {0: '1', 1: '2'}, 5: {2: '3', 3: '4'}, 6: {1: '5'}});
    });
  });

  group('a cell', () {
    test('a shared string is one text over its runs, without the phonetic hints', () {
      final cells = _cells(
        '<c r="A1" t="s"><v>1</v></c><c r="B1" t="s"><v>0</v></c>',
        shared:
            '<sst><si><t>plain</t></si><si><r><rPr><b/></rPr><t>Rue </t></r><r><t xml:space="preserve">du Port</t></r>'
            '<rPh sb="0" eb="1"><t>hint</t></rPh></si></sst>',
      );
      expect([for (final c in cells) c.text], ['Rue du Port', 'plain']);
      expect(cells.first.isNumber, isFalse);
    });

    test('an inline string, a formula by its stored result, true and false, and an error as the person sees it', () {
      final cells = _cells(
        '<c r="A1" t="inlineStr"><is><t>A &amp; B</t></is></c><c r="B1" t="str"><f>A1&amp;"x"</f><v>made</v></c>'
        '<c r="C1"><f>1+1</f><v>2</v></c><c r="D1" t="b"><v>1</v></c><c r="E1" t="b"><v>0</v></c>'
        '<c r="F1" t="e"><f>NA()</f><v>#N/A</v></c><c r="G1" t="str"><f>""</f><v></v></c>',
      );
      expect([for (final c in cells) c.text], ['A & B', 'made', '2', 'true', 'false', '#N/A']);
      expect([for (final c in cells) c.kind], [
        XlsxCellKind.text, XlsxCellKind.text, XlsxCellKind.number, //
        XlsxCellKind.text, XlsxCellKind.text, XlsxCellKind.error,
      ]);
    });

    test('a formula without a stored result is there and says so, not left out', () {
      final cells = _cells('<c r="A1"><f>SUM(B1:B3)</f></c>');
      expect([for (final c in cells) (c.kind, c.text)], [(XlsxCellKind.unsolved, '')]);
    });

    test('a character written as _xHHHH_ is that character', () {
      final cells = _cells('<c t="inlineStr"><is><t>a_x000A_b_x005F_x000A_</t></is></c>');
      expect([for (final c in cells) c.text], ['a\nb_x000A_']);
    });

    test('a number is decimal text of 15 digits with a point and without an exponent', () {
      for (final (raw, text) in [
        ('19.989999999999998', '19.99'), ('1E3', '1000'), ('4006381333931', '4006381333931'), ('0', '0'), //
        ('0.30000000000000004', '0.3'), ('1.5E-3', '0.0015'), ('-2.50', '-2.5'), ('9.9999999999999995E-1', '1'),
        ('999999999999999.9', '1000000000000000'), ('1.2345678901234567E+17', '123456789012346000'), ('-0', '0'),
        ('0.1', '0.1'), ('100', '100'), ('1.0000000000000001E-5', '0.00001'), ('123456.789', '123456.789'),
      ]) {
        expect(_number(raw), text, reason: raw);
      }
      expect([for (final c in _cells('<c><v>12.5</v></c>')) c.isNumber], [true]);
    });

    test('a percentage comes as the person sees it', () {
      final styles = _styles([9, 10, '0.0%', '0.0" %"', r'0.0\%', '#,##0.00']);
      final cells = _cells(
        '<c s="0"><v>0.2</v></c><c s="1"><v>5.5E-2</v></c><c s="2"><v>0.021</v></c><c s="3"><v>0.2</v></c>'
        '<c s="4"><v>0.2</v></c><c s="5"><v>0.2</v></c><c><v>0.2</v></c>',
        styles: styles,
      );
      expect([for (final c in cells) c.text], ['20%', '5.5%', '2.1%', '0.2', '0.2', '0.2', '20%']);
      expect([for (final c in cells) c.isNumber], [false, false, false, true, true, true, false]);
      expect(cells.first.kind, XlsxCellKind.percent);
    });

    test('a number shown with zeros in front has them', () {
      final styles = _styles(['00000', '0', '00.00']);
      expect(_number('1067', styles: styles), '01067');
      expect(_number('75011', styles: styles), '75011');
      final plain = _cells('<c s="1"><v>7</v></c><c s="2"><v>7.5</v></c>', styles: styles);
      expect([for (final c in plain) c.text], ['7', '7.5']);
    });

    test('a date stays its number, and the cell says which moment it shows', () {
      final styles = _styles([14, 'dd/mm/yyyy hh:mm', '[Red]0.00', '[h]:mm', 'General', '0.00 "days"']);
      final cells = _cells(
        '<c s="0"><v>46154</v></c><c s="1"><v>46154.5</v></c><c s="2"><v>5</v></c><c s="3"><v>0.5</v></c>'
        '<c s="4"><v>6</v></c><c s="5"><v>7</v></c>',
        styles: styles,
      );
      expect([for (final c in cells) c.text], ['46154', '46154.5', '5', '0.5', '6', '7']);
      expect(cells.every((c) => c.isNumber), isTrue);
      expect([for (final c in cells) c.moment], [
        DateTime.utc(2026, 5, 12), DateTime.utc(2026, 5, 12, 12), null, DateTime.utc(1899, 12, 31, 12), null, null, //
      ]);
      final mac = _cells('<c s="0"><v>44692</v></c>', styles: styles, workbookPr: '<workbookPr date1904="1"/>');
      expect(mac.single.moment, DateTime.utc(2026, 5, 12), reason: 'days since 1904, as Excel for Mac counted');
    });
  });

  group('a refusal', () {
    test('a small workbook that unpacks to a hundred megabytes stops at the limit', () {
      final bytes = _zip({
        'xl/workbook.xml': '<workbook><sheets><sheet name="One" r:id="rId1"/></sheets></workbook>',
        'xl/_rels/workbook.xml.rels': _rels([('rId1', 'worksheet', 'worksheets/sheet1.xml')]),
        'xl/worksheets/sheet1.xml': Uint8List(100 * 1024 * 1024),
      });
      // Deflate packs a thousand to one at best, and this encoder two hundred to one.
      expect(bytes.length, lessThan(500 * 1024));
      expect(() => readXlsx(bytes, limits: const XlsxReadLimits(unpackedBytes: 1 << 20)), _refusal(XlsxReadProblem.tooLarge));
      expect(() => readXlsx(bytes), _refusal(XlsxReadProblem.tooLarge));
    });

    test('the bytes of all parts count together', () {
      final bytes = _book('<row><c t="s"><v>0</v></c></row>', shared: '<sst><si><t>${'a' * 3000}</t></si></sst>');
      expect(readXlsx(bytes, limits: const XlsxReadLimits(unpackedBytes: 4000)).rows, hasLength(1));
      expect(() => readXlsx(bytes, limits: const XlsxReadLimits(unpackedBytes: 3200)), _refusal(XlsxReadProblem.tooLarge));
    });

    test('the bytes of a part that was refused count as well: past the limit no further sheet is unpacked', () {
      // An empty sheet is named only when nobody looked into it, so the empty ones that are named count what was left
      // packed. The first of them stands before the large sheets and is looked into.
      Uint8List book(String large) => _zip({
        'xl/workbook.xml': '<workbook><sheets>${[for (var i = 1; i <= 41; i++) '<sheet name="S$i" r:id="r$i"/>'].join()}</sheets></workbook>',
        'xl/_rels/workbook.xml.rels': _rels([for (var i = 1; i <= 41; i++) ('r$i', 'worksheet', 'worksheets/s$i.xml')]),
        for (var i = 1; i <= 41; i++)
          'xl/worksheets/s$i.xml': i == 1 ? _sheet('<row><c><v>1</v></c></row>') : i.isEven ? _sheet('') : _sheet(large),
      });
      const limits = XlsxReadLimits(unpackedBytes: 16000);
      final behindTheLimit = [for (var i = 3; i <= 41; i++) 'S$i'];
      final tooLarge = readXlsx(book('<row><c><v>${'7' * 20000}</v></c></row>'), limits: limits);
      expect(_texts(tooLarge), {1: {0: '1'}});
      expect(tooLarge.otherSheets, behindTheLimit);
      // Each of these is small enough and does not match its checksum; three of them reach the limit together.
      final damaged = _stored(book('<row><c><v>${'~' * 4000}</v></c></row>')).map((byte) => byte == 0x7E ? 0x21 : byte);
      expect(readXlsx([...damaged], limits: limits).otherSheets, containsAll(behindTheLimit.skip(6)));
    });

    test('too many rows with content, or a column too far to the right', () {
      final rows = _book('<row r="1"><c><v>1</v></c></row><row r="2"/><row r="900"><c r="C900"><v>1</v></c></row>');
      expect(readXlsx(rows, limits: const XlsxReadLimits(rows: 2, columns: 3)).rows, hasLength(2));
      expect(() => readXlsx(rows, limits: const XlsxReadLimits(rows: 1)), _refusal(XlsxReadProblem.tooLarge));
      expect(() => readXlsx(rows, limits: const XlsxReadLimits(columns: 2)), _refusal(XlsxReadProblem.tooLarge));
    });

    test('a text, nothing at all, a Word file and an OpenDocument table are no workbook', () {
      final word = _zip({
        '_rels/.rels': _rels([('r', 'officeDocument', 'word/document.xml')]),
        'word/document.xml': '<w:document/>',
      });
      final open = _zip({'mimetype': 'application/vnd.oasis.opendocument.spreadsheet', 'content.xml': '<a/>'});
      for (final bytes in [utf8.encode('key;name\n1;A'), <int>[], word, open]) {
        expect(() => readXlsx(bytes), _refusal(XlsxReadProblem.notAWorkbook));
      }
    });

    test('Excel up to 2003 and a workbook behind a password say so', () {
      final old = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, ...List.filled(512, 0)];
      expect(() => readXlsx(old), _refusal(XlsxReadProblem.oldOrLocked));
    });

    test('a damaged one: broken off, a byte changed, XML that does not close, a string or a sheet that is not there', () {
      final good = _book('<row><c><v>1</v></c></row>' * 200);
      final changed = _stored(good);
      expect(readXlsx(changed).rows, hasLength(200));
      changed[latin1.decode(changed).indexOf('<v>1</v>') + 3] = 0x32;
      final missing = _zip({
        'xl/workbook.xml': '<workbook><sheets><sheet name="One" r:id="rId1"/></sheets></workbook>',
        'xl/_rels/workbook.xml.rels': _rels([('rId1', 'worksheet', 'worksheets/gone.xml')]),
      });
      for (final (why, bytes) in [
        ('broken off', good.sublist(0, good.length ~/ 2)),
        ('a byte changed', changed),
        ('not closed', _book('<row><c><v>1</v>')),
        ('no such string', _book('<row><c t="s"><v>4</v></c></row>', shared: '<sst/>')),
        ('no table of strings', _book('<row><c t="s"><v>0</v></c></row>')),
        ('no number', _book('<row><c><v>12,5</v></c></row>')),
        ('rows out of order', _book('<row r="2"><c><v>1</v></c></row><row r="1"><c><v>1</v></c></row>')),
        ('a cell twice', _book('<row r="2"><c r="B2"><v>1</v></c><c r="B2"><v>1</v></c></row>')),
        ('no sheet', missing),
      ]) {
        expect(() => readXlsx(bytes), _refusal(XlsxReadProblem.damaged), reason: why);
      }
    });

    test('a sheet outside the file is not fetched, and an entity of the file is not looked up', () {
      final outside = _zip({
        'xl/workbook.xml': '<workbook><sheets><sheet name="One" r:id="a"/></sheets></workbook>',
        'xl/_rels/workbook.xml.rels':
            '<Relationships><Relationship Id="a" Type="$_rel/worksheet" TargetMode="External" '
            'Target="https://example.org/sheet.xml"/></Relationships>',
      });
      expect(() => readXlsx(outside), _refusal(XlsxReadProblem.damaged));
      final entity = _zip({
        'xl/workbook.xml': '<workbook><sheets><sheet name="One" r:id="a"/></sheets></workbook>',
        'xl/_rels/workbook.xml.rels': _rels([('a', 'worksheet', 's.xml')]),
        'xl/s.xml':
            '<!DOCTYPE worksheet [<!ENTITY x SYSTEM "file:///etc/hosts">]>'
            '${_sheet('<row><c t="inlineStr"><is><t>&x;</t></is></c></row>')}',
      });
      expect(_texts(readXlsx(entity)), {1: {0: '&x;'}});
    });
  });

  group("the project's own writer", () {
    test('what it writes is read back', () {
      final table = readXlsx(
        buildXlsx([
          XlsxSheet(
            name: 'Items',
            rows: [
              ['key', 'name', 'price', 'on'],
              ['007', 'Chair <"&> ', const XlsxAmount(19.99), true],
              [null, null, null, null],
              ['008', null, 1e3, XlsxDate(DateTime.utc(2026, 5, 12))],
            ],
          ),
          const XlsxSheet(name: 'More', rows: [['x']]),
        ]),
      );
      expect((table.name, table.otherSheets.join()), ('Items', 'More'));
      expect(_texts(table), {
        1: {0: 'key', 1: 'name', 2: 'price', 3: 'on'},
        2: {0: '007', 1: 'Chair <"&> ', 2: '19.99', 3: 'true'},
        4: {0: '008', 2: '1000', 3: '46154'},
      });
      expect(table.rows.last.cells[3]!.moment, DateTime.utc(2026, 5, 12));
    });

    test('a column that holds text says so for its empty cells and its texts, in both sets of styles', () {
      for (final amount in const [XlsxAmount(1), XlsxAmount(1, digits: 3)]) {
        final archive = ZipDecoder().decodeBytes(
          buildXlsx([
            XlsxSheet(name: 'T', textColumns: const {1}, rows: [['key', 'barcode', 'price'], ['1', '0123', amount], ['2', null, null]]),
          ]),
        );
        String part(String name) => utf8.decode(archive.findFile(name)!.content);
        final sheet = part('xl/worksheets/sheet1.xml');
        final column = RegExp(r'<col min="2" max="2" width="[0-9.]+" customWidth="1" style="(\d+)"/>').firstMatch(sheet);
        expect(column, isNotNull);
        expect(RegExp('<col [^>]*style=').allMatches(sheet), hasLength(1));
        expect(sheet, contains('<c r="B2" s="${column![1]}" t="inlineStr">'));
        expect(sheet, contains('<c r="B1" s="1" t="inlineStr">'), reason: 'the header stays the header');
        expect(sheet, isNot(contains('r="B3"')));
        final xfs = RegExp(r'<cellXfs count="(\d+)">(.*)</cellXfs>').firstMatch(part('xl/styles.xml'))!;
        final formats = RegExp(r'<xf numFmtId="(\d+)"').allMatches(xfs[2]!).toList();
        expect(formats, hasLength(int.parse(xfs[1]!)));
        expect(formats[int.parse(column[1]!)][1], '49', reason: '49 is the format @');
      }
    });

    test('a workbook that names no such column is byte for byte what it was', () {
      final archive = ZipDecoder().decodeBytes(
        buildXlsx([
          XlsxSheet(
            name: 'A',
            totals: 'Total',
            rows: [['a', 'b', 'c'], ['x', const XlsxAmount(12.5), DateTime.utc(2026, 5, 12, 9)], [true, null, 3]],
          ),
          const XlsxSheet(name: 'B', rows: [['a'], [XlsxAmount(12, digits: 0)]]),
        ]),
      );
      // The parts, not the zip: a zip also holds the minute it was made.
      final parts = [for (final f in archive.files) ...[...utf8.encode(f.name), ...f.content]];
      expect('${sha256.convert(parts)}', 'd89ebd8182c6c3947ecf87e47a8f892a074e3ae681b93dc5579b7be1edbb892d');
    });
  });
}
