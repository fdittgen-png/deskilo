// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What lists the documents of one day puts them in the order their series issued them: 10000 after 9999, where their texts
// would be the other way round. Here: the entries of the books, the tables for a tax audit and the data report of a business.
import 'package:deskilo/features/money/domain/gobd_package.dart';
import 'package:deskilo/features/money/domain/gobd_tables.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_data_report_builder.dart';
import 'package:deskilo/features/workspace/domain/workspace_excel.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/seeded_export_year.dart';

const _given = ['INV-2026-10001', 'INV-2026-9999', 'INV-2026-10000'];
const _issued = ['INV-2026-9999', 'INV-2026-10000', 'INV-2026-10001'];

final _invoices = [for (final number in _given) SeededExportYear.inv1.copyWith(id: number, number: number)];

/// The number of each of [rows].
List<String> _numbers(List<List<Object?>> rows) => [
  for (final row in rows) row.whereType<String>().firstWhere((cell) => cell.startsWith('INV-')),
];

void main() {
  test('the entries of one day in the books', () {
    final entries = [
      for (final number in _given)
        Posting(
          journal: PostingJournal.sales,
          date: DateTime(2026, 12, 31),
          kind: PostingKind.invoice,
          documentId: number,
          documentNumber: number,
          lines: const [],
        ),
    ]..sort(comparePostings);
    expect(entries.map((e) => e.documentNumber), _issued);
  });

  test('the invoices in the tables for a tax audit', () {
    final tables = gobdTables(GobdRequest(
      supplierName: 'Cowork',
      dayOf: (d) => d,
      supplierLocation: 'München',
      from: DateTime(2026),
      to: DateTime(2026, 12, 31),
      invoices: _invoices,
      matches: const {},
      currency: 'EUR',
    ));
    expect(_numbers(tables.first.rows), _issued);
  });

  test('the invoices in the data report of a business', () {
    final report = buildWorkspaceDataReport(WorkspaceExportDetails(
      workspace: const Workspace(id: 'ws-1', name: 'Cowork', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'GOODCODE22'),
      levels: const [],
      plansByLevel: const {},
      memberName: const {},
      ledger: const [],
      events: const [],
      decisions: const {},
      invoices: _invoices,
    ));
    final tables = report.sections.expand((s) => s.tables);
    expect(_numbers(tables.singleWhere((t) => t.key == 'invoices').rows), _issued);
  });
}
