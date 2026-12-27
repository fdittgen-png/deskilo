// SPDX-License-Identifier: AGPL-3.0-or-later
// test-inventory: pure rules -- the files a person keeps come back as the lines they hold, and every refusal has words
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/take_on/domain/read_take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_workbook.dart';
import 'package:deskilo/features/take_on/presentation/take_on_texts.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

const _units = [
  WorkspaceUnit(code: 'piece', dimension: UnitDimension.count, factorNum: 1, factorDen: 1),
  WorkspaceUnit(code: 'BX', dimension: UnitDimension.count, factorNum: 12, factorDen: 1, label: 'Box'),
];

/// A line of each kind as a person types it, with the values a spreadsheet likes to spoil.
const _typed = {
  TakeOnKind.customers: {
    'key': '007', 'company': 'Müller & Co', 'courtesy': 'mrs', 'phone': '+49 351 0123', 'postal_code': '01067', //
    'city': 'Dresden', 'country_code': 'DE', 'capacity': 'business', 'vat_id': 'DE123456789',
  },
  TakeOnKind.suppliers: {
    'key': '0012',
    'name': 'Papier AG',
    'number': '000123',
    'postal_code': '01067',
    'country_code': 'CH',
  },
  TakeOnKind.items: {
    'key': '0100', 'name': 'Chair', 'unit': 'piece', 'price': '1.234', 'vat_rate': '5.5', 'barcode': '0012345678905', //
    'home_place': '01',
  },
  TakeOnKind.stock: {
    'item': '0100',
    'place': '01',
    'quantity': '14',
    'unit': 'BX',
    'unit_cost': '1.234',
    'lot': '0007',
  },
};

/// A refused line [line] with [values].
TakeOnRow _refused(int line, Map<String, String>? values, {String key = 'K', String reason = 'missing'}) => TakeOnRow(
  line: line,
  key: key,
  values: values,
  verdict: TakeOnVerdict.refused,
  refusal: TakeOnLineRefusal(code: DkCode.dkg11, field: 'vat_id', reason: reason, otherLine: 2),
);

/// The cells of the first sheet of [bytes], row by row.
List<List<String>> _cells(List<int> bytes) => [
  for (final row in readXlsx(bytes).rows) [for (final cell in row.cells.values) cell.text],
];

void main() {
  final words = <String, (AppLocalizations, TakeOnFileWords Function(TakeOnKind))>{};

  setUpAll(() async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await loadAppLocalizations(locale);
      final columns = await takeOnWords(l10n, locale: locale.languageCode, units: _units);
      words[locale.languageCode] = (l10n, (kind) => takeOnFileWords(l10n, kind, columns));
    }
  });

  test('every column of a kind has a title of its own in five languages, and every code a word', () {
    expect(words, hasLength(5));
    for (final MapEntry(key: language, value: (_, of)) in words.entries) {
      for (final kind in TakeOnKind.values) {
        final columns = [...kind.columns, ...TakeOnKind.passedOver];
        final titles = [for (final column in columns) of(kind).columns.titles[column]];
        expect(titles, everyElement(isNotNull), reason: '$language $kind');
        expect(
          titles.map((t) => t!.toLowerCase()).toSet(),
          hasLength(columns.length),
          reason: '$language $kind $titles',
        );
      }
      final codes = of(TakeOnKind.items).columns.codes;
      expect(codes['country_code'], containsPair('DE', isNot('DE')), reason: language);
      expect(
        (codes['unit']!.keys, codes['courtesy']!.keys, codes['capacity']!.keys).toString(),
        '((piece, BX), (mr, mrs), (business, consumer))',
      );
    }
  });

  for (final kind in TakeOnKind.values) {
    for (final language in ['en', 'fr', 'de', 'es', 'it']) {
      test('a template of ${kind.name} that is filled in gives exactly the lines typed: $language', () {
        final file = words[language]!.$2(kind);
        final empty = takeOnTemplate(kind, file);
        expect(() => readTakeOnFile(kind, 't.xlsx', empty, file.columns), throwsA(isA<TakeOnEmpty>()));
        final rows = _cells(empty);
        expect(rows.first, kind.columns);
        expect(rows[1].first, '# ${file.columns.titleOf(kind.keyColumn)}');
        expect(rows, hasLength(3), reason: 'names, titles, example');

        // the lines are typed under the example, into the cells the template has prepared: once with codes, once in words
        final typed = _typed[kind]!;
        String word(String column) => file.columns.codes[column]?[typed[column]] ?? typed[column] ?? '';
        final filled = buildXlsx([
          XlsxSheet(
            name: file.sheet,
            rows: [
              ...rows,
              for (final value in [(String c) => typed[c] ?? '', word])
                [
                  for (final column in kind.columns)
                    if (TakeOnKind.numbers.contains(column)) num.parse(typed[column]!) else value(column),
                ],
            ],
          ),
        ]);
        final read = readTakeOnFile(kind, 't.xlsx', filled, file.columns);
        expect([for (final line in read.lines) line.values], [typed, typed]);
        expect([...read.notes, for (final line in read.lines) line.row], [2, 3, 4, 5]);
      });
    }
  }

  test('a template keeps the zero in front of what is typed into its text columns', () {
    for (final kind in TakeOnKind.values) {
      expect(TakeOnKind.texts, contains(kind.keyColumn));
    }
    expect(TakeOnKind.texts, containsAll(['postal_code', 'phone', 'barcode', 'vat_id', 'number', 'lot']));
    expect(TakeOnKind.texts.intersection(TakeOnKind.numbers), isEmpty);
  });

  test('refused lines come in the shape of the template and are read again without the two columns beside them', () {
    for (final MapEntry(key: language, value: (l10n, of)) in words.entries) {
      for (final kind in TakeOnKind.values) {
        final file = of(kind);
        final bytes = takeOnRefusedFile(
          kind,
          [
            _refused(17, _typed[kind]),
            const TakeOnRow(line: 18, key: 'fine', values: {}, verdict: TakeOnVerdict.accepted),
          ],
          file,
          reasonOf: (refusal) => takeOnReasonText(l10n, refusal),
        );
        final rows = _cells(bytes);
        expect(rows.first, [...kind.columns, ...TakeOnKind.passedOver]);
        expect(rows, hasLength(4), reason: 'only the refused line');
        expect(rows.last.reversed.take(2).toList(), [l10n.takeOnReasonMissing(l10n.exportColumnNameVatId), '17']);
        final again = readTakeOnFile(kind, 'refused.xlsx', bytes, file.columns);
        expect(again.lines.single.values, _typed[kind], reason: '$language $kind');
        expect(again.readByFormat, isEmpty, reason: '1.234 is a number and not a text');
      }
    }
  });

  test('refused lines whose values are gone keep their row, their key and the reason, and the file says so', () {
    final (l10n, of) = words['de']!;
    final rows = _cells(
      takeOnRefusedFile(
        TakeOnKind.stock,
        [_refused(9, null, key: TakeOnRow.stockKey('0100', 'MAIN'))],
        of(TakeOnKind.stock),
        reasonOf: (refusal) => takeOnReasonText(l10n, refusal),
      ),
    );
    expect(rows[3].first, '# ${l10n.takeOnValuesGoneNote}');
    expect(rows.last.where((cell) => cell.isNotEmpty).take(3), ['0100', 'MAIN', '9']);
  });

  test('the old key stands beside the number of today, and a record that was there says so', () {
    final (l10n, of) = words['en']!;
    const hit = PersonHit(kind: PersonHitKind.member, id: 'm', name: 'Mia', reason: 'email');
    const quiet = PersonHit(
      kind: PersonHitKind.supplier,
      id: 's',
      name: 'Meier',
      reason: 'name',
      strength: PersonHitStrength.nameOnly,
    );
    const rows = [
      TakeOnRow(line: 4, key: '007', verdict: TakeOnVerdict.accepted, recordId: 'a'),
      TakeOnRow(line: 5, key: '008', verdict: TakeOnVerdict.known, recordId: 'b', remarks: [hit, quiet]),
      TakeOnRow(line: 6, key: '009', verdict: TakeOnVerdict.refused),
    ];
    const records = {'a': (number: 'K-1', name: 'Müller'), 'b': (number: 'K-2', name: 'Meier')};
    final cells = _cells(takeOnNumbersFile(TakeOnKind.customers, rows, records, of(TakeOnKind.customers)));
    expect(cells.first, [l10n.takeOnColumnKey, l10n.takeOnColumnNewNumber, 'Company', l10n.takeOnColumnRemark]);
    expect(
      [for (final row in cells.skip(1)) row.where((c) => c.isNotEmpty).toList()],
      [
        ['007', 'K-1', 'Müller'],
        [
          '008',
          'K-2',
          'Meier',
          '${l10n.takeOnWasThere}; Probably the same · Mia is here already: member; Meier is here already: supplier',
        ],
      ],
    );
    final items = _cells(takeOnNumbersFile(TakeOnKind.items, rows, records, of(TakeOnKind.items)));
    expect(items.first[1], l10n.stockItemFactBarcode, reason: 'an item has no number of its own');
  });

  test('every field and reason the server can name has its sentence in five languages', () {
    final sources = [
      for (final file in Directory('supabase/schema/functions').listSync().whereType<File>())
        if (file.uri.pathSegments.last.startsWith('take_on_')) file.readAsStringSync(),
    ].join('\n');
    final pairs = <(String, String)>{
      for (final m in RegExp(r'"field": "(\w+)", "reason": "(\w+)"').allMatches(sources)) (m[1]!, m[2]!),
      for (final m in RegExp(r"'field', '(\w+)', 'reason', '(\w+)'").allMatches(sources)) (m[1]!, m[2]!),
    };
    // the lines judged as they are stored: (4, name_line < line, k.key_field, 'repeated', name_line)
    for (final m in RegExp(r"\(\d, .*?, (k\.key_field|'\w+'), '(\w+)', ").allMatches(sources)) {
      final field = m[1]!.replaceAll("'", '');
      pairs.addAll([
        for (final f in field == 'k.key_field' ? ['key', 'item'] : [field]) (f, m[2]!),
      ]);
    }
    // a field that is handed in: whoever calls the helper names it
    for (final helper in ['take_on_decimal', 'take_on_place']) {
      final body = File('supabase/schema/functions/$helper.sql').readAsStringSync();
      final reasons = [for (final m in RegExp(r"'field', p_field, 'reason', '(\w+)'").allMatches(body)) m[1]!];
      final fields = {for (final m in RegExp("$helper\\([^\n]*?, '(\\w+)'").allMatches(sources)) m[1]!};
      expect(reasons, isNotEmpty, reason: helper);
      expect(fields, isNotEmpty, reason: helper);
      pairs.addAll([
        for (final field in fields)
          for (final reason in reasons) (field, reason),
      ]);
    }
    final missing = RegExp(r"case when v_place is null then '(\w+)' else '(\w+)' end, 'reason', '(\w+)'")
        .firstMatch(sources)!;
    pairs.addAll([(missing[1]!, missing[3]!), (missing[2]!, missing[3]!)]);
    expect(
      pairs,
      containsAll([
        ('quantity', 'missing'),
        ('home_place', 'ambiguous'),
        ('unit_cost', 'malformed'),
        ('barcode', 'repeated'),
      ]),
    );
    expect(pairs, hasLength(greaterThan(30)));
    // which lines are shown is chosen by the app, never typed by a person
    expect(pairs.remove(('filter', 'unknown')), isTrue);

    for (final MapEntry(key: language, value: (l10n, of)) in words.entries) {
      for (final (field, reason) in pairs) {
        final said = takeOnReasonText(
          l10n,
          TakeOnLineRefusal(code: DkCode.dkg11, field: field, reason: reason, otherLine: 2),
        );
        final fallback = [
          l10n.takeOnReasonOtherLine,
          l10n.takeOnReasonOtherColumn(of(TakeOnKind.items).columns.titleOf(field)),
        ];
        expect(fallback, isNot(contains(said)), reason: '$language $field $reason');
      }
    }
  });

  test('the refusal of a writer takes the words of the app, and an unknown one names its column', () {
    final (l10n, _) = words['en']!;
    String said(String code, {String? field, String? reason}) =>
        takeOnReasonText(l10n, TakeOnLineRefusal(code: code, field: field, reason: reason, message: 'server words'));
    expect(said(DkCode.dkn01), l10n.refusalPermission);
    expect(said(DkCode.dkg11, field: 'barcode', reason: 'gtin_check'), isNot(contains('cannot say why')));
    expect(said(DkCode.dkg11, field: 'name', reason: 'moon'), l10n.takeOnReasonOtherColumn('Name'));
    expect(said(PgCode.checkViolation), l10n.takeOnReasonOtherLine);
    expect(said(PgCode.raiseException), isNot(contains('server words')));
  });
}
