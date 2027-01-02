// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bank report says who of the business recorded a payment, and says nothing where nobody may be named: a payment the
// customer declared, somebody whose profile is closed, a server that tells no name.
import 'dart:async';

import 'package:deskilo/features/money/application/bank_reconciliation_reader.dart';
import 'package:deskilo/features/money/domain/bank/bank_line_booked.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/reconciliation_report.dart';
import 'package:deskilo/features/money/presentation/bank_reconciliation_archive.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/business_letters.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

/// A row of the movement of a payment, as the server sends it; [by] is the name it tells, null from a server without it.
Map<String, Object?> _row(String? by) => {
  'id': 'l1',
  'position': 1,
  'booking_date': '2026-10-01',
  'value_date': '2026-10-01',
  'amount_cents': 6000,
  'currency': 'EUR',
  'status': 'recorded',
  'payment_member_id': 'c-1',
  'payment_member_name': 'Zoé Lumière',
  if (by != null) 'recorded_by_name': by,
};

/// A reader whose one statement holds the movement of [_row].
class _Reader extends Fake implements BankReconciliationReader {
  _Reader(this.by);

  final String? by;

  @override
  Future<List<BankReconciliationReport>> readYear({
    required String workspaceId,
    required int year,
    List<BankAccount> accounts = const [],
    BankFileLimits? sourceLimits,
  }) async => [
    BankReconciliationReport(
      statement: StoredBankStatement(
        id: 's1', format: BankFileFormat.camt053, account: 'FR76', currency: 'EUR',
        from: DateTime.utc(year), to: DateTime.utc(year), lineCount: 1, openCount: 0,
      ),
      lines: [StoredBankLine.fromJson(_row(by))!],
    ),
  ];
}

/// The text of the report on paper, without blanks: a PDF breaks a line where it has to.
Future<String> _paper(WidgetTester tester, String? by) async {
  final (:context, :ref, shared: _) = await pumpLetterBusiness(tester, overrides: [
    bankReconciliationReaderProvider.overrideWithValue(_Reader(by)),
    bankAccountsProvider.overrideWith((ref, workspaceId) async => const []),
    enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.bankImport}),
    myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
  ]);
  await tester.pump(const Duration(seconds: 1));
  Map<String, List<int>>? made;
  Object? failed;
  unawaited(BankReconciliationArchive(context, ref).build(workspaceId: 'ws-1', year: kTestNow.year).then((files) {
    made = files;
  }, onError: (Object e) {
    failed = e;
  }));
  await untilRealAndPumped(tester, () => made != null || failed != null, what: 'the archive of the year');
  final files = made ?? fail('no archive: $failed');
  final pdf = files.entries.singleWhere((f) => f.key.endsWith('.pdf')).value;
  return pdfPageLines(Uint8List.fromList(pdf)).join().replaceAll(RegExp(r'\s+'), '');
}

void main() {
  testWidgets('the paper names who recorded the payment', (tester) async {
    final paper = await _paper(tester, 'Bruno Morel');
    expect(paper, contains('ZoéLumière'));
    expect(paper, contains('RecordedbyBrunoMorel'));
  });

  testWidgets('nobody named: the paper says nothing of it', (tester) async {
    final paper = await _paper(tester, '');
    expect(paper, contains('ZoéLumière'));
    expect(paper, isNot(contains('Recordedby')));
  });

  testWidgets('a server that tells no name: the paper says nothing of it', (tester) async {
    expect(await _paper(tester, null), isNot(contains('Recordedby')));
  });

  test('the name stays with the movement when a note or an entry changes, and is not in a recording', () {
    const booked = BankLineBooked(recordedBy: 'Bruno Morel');
    expect(booked.waitingFor(null).recordedBy, 'Bruno Morel');
    expect(booked.without('e').recordedBy, 'Bruno Morel');
    expect(booked.withoutWords.recordedBy, isEmpty);
  });
}
