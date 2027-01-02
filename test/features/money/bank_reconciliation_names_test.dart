// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bank report names the customer who paid, as the page does: it waits for
// the names, on the sheet, in its file and in the archive of the year.
import 'dart:async';

import 'package:deskilo/features/money/application/bank_reconciliation_reader.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/reconciliation_report.dart';
import 'package:deskilo/features/money/presentation/bank_reconciliation_actions.dart';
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

/// [text] without blanks: a PDF breaks a line where it has to.
String _bare(String text) => text.replaceAll(RegExp(r'\s+'), '');

/// One statement with the payment of the member c-1, whose movement names nobody.
final _report = BankReconciliationReport(
  statement: StoredBankStatement(
    id: 's1', format: BankFileFormat.camt053, account: 'FR76', currency: 'EUR',
    from: DateTime.utc(kTestNow.year), to: DateTime.utc(kTestNow.year), lineCount: 1, openCount: 0,
  ),
  lines: [
    StoredBankLine(
      id: 'l1', position: 1, bookingDate: DateTime.utc(kTestNow.year), valueDate: DateTime.utc(kTestNow.year),
      amountCents: 6000, currency: 'EUR', status: BankLineStatus.recorded, paymentMemberId: 'c-1',
    ),
  ],
);

/// A reader that answers [_report].
class _Reader extends Fake implements BankReconciliationReader {
  @override
  Future<BankReconciliationReport> read({
    required String workspaceId,
    required String statementId,
    List<BankAccount> accounts = const [],
    BankFileLimits? sourceLimits,
  }) async => _report;

  @override
  Future<List<BankReconciliationReport>> readYear({
    required String workspaceId,
    required int year,
    List<BankAccount> accounts = const [],
    BankFileLimits? sourceLimits,
  }) async => [_report];
}

void main() {
  testWidgets('the report waits for the names and prints the one of who paid', (tester) async {
    final names = Completer<Map<String, String>>();
    final (:context, :ref, :shared) = await pumpLetterBusiness(tester, overrides: [
      bankReconciliationReaderProvider.overrideWithValue(_Reader()),
      bankAccountsProvider.overrideWith((ref, workspaceId) async => const []),
      memberNamesAsSentProvider.overrideWith((ref) => names.future),
    ]);
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    unawaited(BankReconciliationActions(context, ref).show(workspaceId: 'ws-1', statementId: 's1', title: 'Rapport'));
    await settle();
    final share = find.byKey(const ValueKey('bank-reconciliation-report-share'));
    expect(share, findsNothing, reason: 'no paper before the names are read');
    names.complete(const {'c-1': 'Zoé Lumière'});
    await settle();
    await tester.tap(share);
    await untilRealAndPumped(tester, () => shared.isNotEmpty, what: 'the file of the report');
    final paper = _bare(pdfPageLines(Uint8List.fromList(shared.single.bytes)).join());
    expect(paper, contains('ZoéLumière'));
    expect(paper, isNot(contains('sansnom')));
  });

  testWidgets('the archive of the year names who paid', (tester) async {
    final (:context, :ref, shared: _) = await pumpLetterBusiness(tester, overrides: [
      bankReconciliationReaderProvider.overrideWithValue(_Reader()),
      bankAccountsProvider.overrideWith((ref, workspaceId) async => const []),
      memberNamesAsSentProvider.overrideWith((ref) async => const {'c-1': 'Zoé Lumière'}),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.bankImport}),
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
    ]);
    Map<String, List<int>>? made;
    Object? failed;
    await tester.pump(const Duration(seconds: 1));
    unawaited(BankReconciliationArchive(context, ref).build(workspaceId: 'ws-1', year: kTestNow.year)
        .then((files) => made = files, onError: (Object e) {
      failed = e;
      return const <String, List<int>>{};
    }));
    await untilRealAndPumped(tester, () => made != null || failed != null, what: 'the archive of the year');
    final files = made ?? fail('no archive: $failed');
    final pdf = files.entries.singleWhere((f) => f.key.endsWith('.pdf')).value;
    expect(_bare(pdfPageLines(Uint8List.fromList(pdf)).join()), contains('ZoéLumière'));
  });
}
