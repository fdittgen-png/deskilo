// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_xlsx/deskilo_xlsx.dart';

import 'take_on_batch.dart';
import 'take_on_kind.dart';
import 'take_on_words.dart';

/// The words of the files a person keeps, in the person's language.
class TakeOnFileWords {
  /// The words for the files of one kind.
  const TakeOnFileWords({
    required this.columns,
    required this.sheet,
    required this.exampleItem,
    required this.valuesGone,
    required this.newNumber,
    required this.remark,
    required this.wasThere,
    required this.alike,
  });

  /// The titles of the columns and the words of the codes, the same ones a file is read with.
  final TakeOnWords columns;

  /// The name of the sheet.
  final String sheet;

  /// What an item is called in the example.
  final String exampleItem;

  /// Why a file of refused lines has no values any more.
  final String valuesGone;

  /// The title of the number a record has now.
  final String newNumber;

  /// The title of the column for what else is to be said about a line.
  final String remark;

  /// What is said of a line whose record was there before.
  final String wasThere;

  /// What is said of a record a line resembles, as at the line on the page.
  final String Function(TakeOnRemark remark) alike;
}

/// What the business calls a record now: its [number], or the barcode of an item, and its [name].
typedef TakeOnRecord = ({String number, String name});

/// The empty file a person fills in for [kind]: the machine names, the titles and an example as notes the reader
/// passes over.
List<int> takeOnTemplate(TakeOnKind kind, TakeOnFileWords words) => _workbook(kind, words, kind.columns, const []);

/// The example of [kind]: its template with [lines] in it, each by the machine names of its columns.
List<int> takeOnExample(TakeOnKind kind, List<Map<String, String>> lines, TakeOnFileWords words) => _workbook(
  kind,
  words,
  kind.columns,
  [
    for (final line in lines) [for (final column in kind.columns) _cell(column, line[column])],
  ],
);

/// The refused [rows] of a file in the shape of its template, so that the person corrects them in it and brings it
/// again. Beside the values stand the row in their own table, what [reasonOf] says of the refusal and whom it resembles.
List<int> takeOnRefusedFile(
  TakeOnKind kind,
  List<TakeOnRow> rows,
  TakeOnFileWords words, {
  required String Function(TakeOnLineRefusal refusal) reasonOf,
}) {
  final refused = [
    for (final row in rows)
      if (row.refusal != null) row,
  ];
  return _workbook(
    kind,
    words,
    [...kind.columns, ...TakeOnKind.passedOver],
    [
      if (refused.any((row) => row.values == null)) ['# ${words.valuesGone}'],
      for (final row in refused)
        [
          for (final column in kind.columns) _cell(column, (row.values ?? row.keyValues(kind))[column]),
          row.line,
          [reasonOf(row.refusal!), ...row.remarks.map(words.alike)].join('; '),
        ],
    ],
  );
}

/// The key of the old system beside what the business calls the record now, for every one of [rows] that has a record.
/// [records] holds the records by their id; one that is not among them keeps its key and an empty number.
List<int> takeOnNumbersFile(
  TakeOnKind kind,
  List<TakeOnRow> rows,
  Map<String, TakeOnRecord> records,
  TakeOnFileWords words,
) => buildXlsx([
  XlsxSheet(
    name: words.sheet,
    textColumns: const {0, 1, 2, 3},
    rows: [
      [
        words.columns.titleOf(kind.keyColumn),
        if (kind == TakeOnKind.items) words.columns.titleOf('barcode') else words.newNumber,
        words.columns.titleOf(kind == TakeOnKind.customers ? 'company' : 'name'),
        words.remark,
      ],
      for (final row in rows)
        if (row.recordId case final id?)
          [
            row.key,
            records[id]?.number,
            records[id]?.name,
            if (row.verdict == TakeOnVerdict.known || row.remarks.isNotEmpty)
              [
                if (row.verdict == TakeOnVerdict.known) words.wasThere,
                ...row.remarks.map(words.alike),
              ].join('; '),
          ],
    ],
  ),
]);

/// A workbook with [columns], their titles, an example of [kind] and the [lines].
List<int> _workbook(TakeOnKind kind, TakeOnFileWords words, List<String> columns, List<List<Object?>> lines) {
  final example = _example(words);
  List<Object?> note(String? Function(String column) of) => [
    for (final (place, column) in columns.indexed)
      if (place == 0) '# ${of(column)}' else of(column),
  ];
  return buildXlsx([
    XlsxSheet(
      name: words.sheet,
      textColumns: {
        for (final (place, column) in columns.indexed)
          if (TakeOnKind.texts.contains(column)) place,
      },
      rows: [columns, note(words.columns.titleOf), note((column) => example[column]), ...lines],
    ),
  ]);
}

/// [value] as the cell of [column]. A number goes as a number: as a text, 1.234 would be read once more in the person's
/// own format. One that is none stays as it was typed, for the person to correct.
Object? _cell(String column, String? value) {
  if (value == null || !TakeOnKind.numbers.contains(column)) return value;
  return RegExp(r'^-?[0-9]{1,15}(\.[0-9]+)?$').hasMatch(value) ? num.parse(value) : value;
}

/// An example for every column; the names of the kinds share one where they mean the same.
Map<String, String> _example(TakeOnFileWords words) {
  String word(String column, String code) => words.columns.codes[column]?[code] ?? code;
  const vatId = 'FR40303265045';
  return {
    'key': '1001', 'company': 'Atelier Martin', 'courtesy': word('courtesy', 'mrs'), 'first_name': 'Anna', //
    'last_name': 'Martin', 'vat_id': vatId, 'legal_id': '303265045', 'email': 'office@example.com',
    'phone': '+33 1 99 00 12 34', 'street': '12 rue Centrale', 'postal_code': '01000', 'city': 'Bourg-en-Bresse',
    'subdivision': '',
    'country_code': word('country_code', vatId.substring(0, 2)),
    'capacity': word('capacity', 'business'),
    'name': words.exampleItem, 'number': 'S-001', 'contact': 'Anna Martin', 'unit': word('unit', 'piece'),
    'price': '120', 'vat_rate': '20', 'barcode': '0012345678905', 'home_place': 'MAIN', 'item': '1001',
    'place': 'MAIN', 'quantity': '14', 'unit_cost': '80', 'lot': 'L-001',
  };
}
