// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A list the field picker inserts prints one row for each of its entries.
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_placeholder.dart';
import 'package:deskilo/features/money/presentation/widgets/report_field_picker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Three rows for the loop [markup]: every field it reads carries the number of its row.
List<Map<String, Object?>> _threeRows(String markup) {
  final names = {for (final m in RegExp(r'\{\{ \w+\.(\w+) \}\}').allMatches(markup)) m.group(1)!};
  expect(names, isNotEmpty, reason: markup);
  return [
    for (var row = 1; row <= 3; row++) {for (final name in names) name: 'value$row'},
  ];
}

/// The words of a printed [block].
String _wordsOf(ReportBlock block) => switch (block) {
      ReportTableRow(:final cells) => cells.join(' '),
      ReportText(:final text) => text,
      _ => '',
    };

void main() {
  final lists = [for (final p in ReportPlaceholder.values) if (p.fill == ReportPlaceholderFill.list) p.key];

  for (final field in lists) {
    test('$field prints three rows as three rows', () {
      final markup = reportFieldMarkup(field);
      final report = renderReportBands(bands: ReportBands(body: markup), data: {field: _threeRows(markup)})!;
      final rows = report.body.map(_wordsOf).where((words) => words.isNotEmpty).toList();
      expect(rows, hasLength(3), reason: rows.join(' / '));
      for (final (at, row) in rows.indexed) {
        expect(RegExp(r'value\d').allMatches(row).map((m) => m.group(0)).toSet(), {'value${at + 1}'}, reason: row);
      }
    });
  }

  test('a subscription row ends its line too, beside a row of another kind', () {
    final report = renderReportBands(bands: ReportBands(body: reportFieldMarkup('lines')), data: const {
      'lines': [
        {'kind': 'subscription', 'month': 'May', 'pct': '50', 'amount': '10'},
        {'kind': 'other', 'label': 'Coffee', 'amount': '2'},
      ],
    })!;
    expect(report.body.map(_wordsOf).where((w) => w.isNotEmpty), ['May 50 % 10', 'Coffee 2']);
  });
}
