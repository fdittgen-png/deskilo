// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "This comes back regularly" on an open debit of the bank list: the saved contract is offered on the debit at once.
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/bank/bank_expected.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/expense_schedule_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/mock_providers.dart';

/// The supplier the debit went to.
const _opale = Supplier(id: 'opale', number: '3', name: 'Opale Telecom');

void main() {
  testWidgets('a debit becomes a recurring cost, and the list read again offers its period on the debit', (tester) async {
    final now = DateTime(2026, 12, 21, 10);
    final money = DemoMoney(clock: () => now);
    final bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 12, 21))
      // the server proposes the open periods of a contract whose supplier the debit names
      ..openExpected = () => [
        for (final o in money.contractPeriods.occurrencesByLease.values.expand((l) => l))
          if (o.matchedCents == 0)
            (
              occurrence: ExpectedOccurrence(
                id: o.id,
                dueOn: o.dueOn,
                amountCents: o.expectedCents,
                supplierId: _opale.id,
                supplier: _opale.name,
                label: 'Telephone',
                namedBy: ExpectedNamedBy.iban,
                fit: ExpectedFit.exact,
              ),
              iban: 'FR7612345678901234567890185',
            ),
      ];
    await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          BankLine(
            position: 1,
            bookingDate: DateTime.utc(2026, 12, 3),
            valueDate: DateTime.utc(2026, 12, 3),
            amountCents: -2499,
            currency: 'EUR',
            transactionId: 'T1',
            counterpartyName: 'OPALE TELECOM',
            counterpartyIban: 'FR7612345678901234567890185',
            remittance: 'Telephone',
          ),
        ],
      ),
      sourceSha256: 'e' * 64,
      fileName: 'december.xml',
    );
    final statement = (await bank.fetchStatements('ws-1')).single;
    final line = (await bank.fetchLines(statement.id)).single;
    final workspace = FakeWorkspaceRepository.withWorkspace().workspaces.first;
    tester.view.physicalSize = const Size(1400, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(FixedClock(now)), realClockProvider.overrideWithValue(FixedClock(now)),
          enabledFeaturesSyncProvider.overrideWithValue(const {
            WorkspaceFeature.purchases,
            WorkspaceFeature.scheduledExpenses,
            WorkspaceFeature.supplyExpenses,
          }),
          myPermissionsProvider.overrideWithValue(const {WorkspacePermission.managePurchases}),
          currentWorkspaceProvider.overrideWith((ref) async => workspace),
          bankStatementRepositoryProvider.overrideWithValue(bank),
          purchaseRepositoryProvider.overrideWithValue(FakePurchaseRepository(workspaceId: 'ws-1')),
          expenseRepositoryProvider.overrideWithValue(money.expenses),
          leaseCommitmentRepositoryProvider.overrideWithValue(money.contractPeriods),
          suppliersProvider.overrideWith((ref, ws) async => const [_opale]),
          scheduleSuppliersProvider(workspace.id).overrideWith((ref) async => const [_opale]),
          invoicesProvider.overrideWith((ref) async => const []),
          invoiceMatchesProvider.overrideWith((ref) async => const {}),
          workspaceMembersProvider.overrideWith((ref) async => const []),
          memberNamesProvider.overrideWith((ref) async => const {}),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                ref.watch(currentWorkspaceProvider); // as in the app: the business is read before anybody presses
                return BankLinesView(
                  workspaceId: 'ws-1',
                  statement: statement,
                  canMatch: true,
                  canReconcile: true,
                  canRecordBill: true,
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> press(String key) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    await press('bank-line-tile-${line.id}');
    expect(find.textContaining('Telephone of December'), findsNothing);
    await press('bank-out-recurring');
    await press('schedule-submit');
    final saved = money.expenseSchedules.single;
    expect((saved.supplierId, saved.startsOn), (_opale.id, DateTime.utc(2026, 12, 3)));

    await press('bank-line-tile-${line.id}');
    expect(find.textContaining('Telephone of December'), findsOneWidget);
  });
}
