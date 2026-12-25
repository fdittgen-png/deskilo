// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 PR 3 -- "this comes back every month". In the detail of an approved bill recorded from a bank debit, the
// offer to make it a contract the business pays itself; it opens the form of a recurring cost with
// the supplier, the amount and the day proposed: monthly, from the debit's day one month
// later. Absent when that supplier already has a live contract of that amount and rhythm, for a bill not recorded from a debit, for a
// bill not approved, and without the form's own gate (scheduled expenses on, managePurchases held).
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/features/money/domain/bank/bank_line_parts.dart';
import 'package:deskilo/features/money/domain/business_contract.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_recurring_offer.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/expense_schedule_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

const _phone = Supplier(id: 'sup-phone', number: '3', name: 'Opale Telecom');

PurchaseDetail _bill({PurchaseState state = PurchaseState.approved, String id = 'bill-1'}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: PurchaseKind.bill,
    state: state,
    category: '',
    reference: 'F-12',
    currency: 'EUR',
    supplierId: _phone.id,
  ),
  revision: 1,
  lines: const [PurchaseLine(lineNo: 1, description: 'Telephone and internet', grossCents: 4790)],
  sources: const [],
  supplierName: _phone.name,
  supplierNumber: _phone.number,
);

/// The debit of 5 December 2026 the bill was recorded from.
final _debit = PurchaseBankLines(
  from: PurchaseBankLine(
    id: 'line-1',
    statementId: 'st-1',
    bookingDate: DateTime.utc(2026, 12, 5),
    amountCents: -4790,
    currency: 'EUR',
    counterpartyName: 'OPALE TELECOM',
  ),
);

ExpenseSchedule _contract(
  int cents, {
  ScheduleStatus status = ScheduleStatus.active,
  ScheduleUnit unit = ScheduleUnit.month,
  int every = 1,
}) => ExpenseSchedule(
  id: 'contract-9',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  title: 'Telephone',
  amountCents: cents,
  startsOn: DateTime(2026),
  unit: unit,
  every: every,
  status: status,
  supplierId: _phone.id,
  contractId: 'contract-9',
);

Future<void> _pump(
  WidgetTester tester,
  DemoMoney money, {
  PurchaseDetail? bill,
  PurchaseBankLines? lines,
  Set<WorkspaceFeature> features = const {
    WorkspaceFeature.purchases,
    WorkspaceFeature.scheduledExpenses,
    WorkspaceFeature.bankImport,
    WorkspaceFeature.supplyExpenses,
  },
  bool managePurchases = true,
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository.withWorkspace().workspaces.first;
  final detail = bill ?? _bill();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        enabledFeaturesSyncProvider.overrideWithValue(features),
        myPermissionsProvider.overrideWithValue({if (managePurchases) WorkspacePermission.managePurchases}),
        currentWorkspaceProvider.overrideWith((ref) async => workspace),
        expenseRepositoryProvider.overrideWithValue(money.expenses),
        invalidationLookupProvider.overrideWithValue(invalidationFor), // a saved contract is read again by its table
        expenseCategoryRepositoryProvider.overrideWith((ref) => InMemoryExpenseCategories()),
        scheduleSuppliersProvider(workspace.id).overrideWith((ref) async => const [_phone]),
        suppliersProvider(workspace.id).overrideWith((ref) async => const [_phone]),
        purchaseBankLinesProvider.overrideWith((ref, key) async => lines ?? _debit),
        purchaseRepositoryProvider.overrideWithValue(_OneBill(detail)),
        leaseCommitmentRepositoryProvider.overrideWithValue(money.contractPeriods),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListView(children: [PurchaseRecurringOffer(workspaceId: workspace.id, detail: detail)]),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The purchases of a business that has this one bill.
class _OneBill extends FakePurchaseRepository {
  _OneBill(this.bill);

  final PurchaseDetail bill;

  @override
  Future<PurchaseDetail> fetchDetail(String workspaceId, String purchaseId) async => bill;
}

final _offer = find.byKey(const ValueKey('purchase-recurring-offer'));

void main() {
  testWidgets('an approved bill from a debit, its supplier without a contract: the offer is shown', (tester) async {
    await _pump(tester, DemoMoney());
    expect(_offer, findsOneWidget);
    expect(find.text('This comes back every month'), findsOneWidget);
  });

  testWidgets('the supplier already has a contract of that amount: no offer', (tester) async {
    final money = DemoMoney()..expenseSchedules.add(_contract(4790));
    await _pump(tester, money);
    expect(_offer, findsNothing);
  });

  testWidgets('a contract of another amount, or one that has ended, does not cover the bill', (tester) async {
    final money = DemoMoney()..expenseSchedules.addAll([_contract(3500), _contract(4790, status: ScheduleStatus.ended)]);
    await _pump(tester, money);
    expect(_offer, findsOneWidget);
  });

  testWidgets('a quarterly contract of the same supplier and amount leaves the monthly offer', (tester) async {
    // the server refuses only a second live contract of the same supplier, amount AND rhythm, so it saves this one
    final money = DemoMoney()
      ..expenseSchedules.addAll([_contract(4790, every: 3), _contract(4790, unit: ScheduleUnit.year)]);
    await _pump(tester, money);
    expect(_offer, findsOneWidget);
  });

  testWidgets('a bill not recorded from a debit: no offer', (tester) async {
    await _pump(tester, DemoMoney(), lines: const PurchaseBankLines());
    expect(_offer, findsNothing);
  });

  testWidgets('a bill not yet approved: no offer', (tester) async {
    await _pump(tester, DemoMoney(), bill: _bill(state: PurchaseState.pending));
    expect(_offer, findsNothing);
  });

  testWidgets('the form\'s gate: without scheduled expenses or managePurchases, no offer', (tester) async {
    await _pump(tester, DemoMoney(), features: const {
      WorkspaceFeature.purchases,
      WorkspaceFeature.bankImport,
    });
    expect(_offer, findsNothing);
    await _pump(tester, DemoMoney(), managePurchases: false);
    expect(_offer, findsNothing);
  });

  testWidgets('for a running contract of another amount the bill is matched to its period, and no second contract is made', (
    tester,
  ) async {
    final money = DemoMoney();
    money.expenseSchedules.add(_contract(3990));
    for (final month in [10, 11, 12]) {
      money.contractPeriods.addPeriod(
        'contract-9',
        scheduleId: 'contract-9',
        dueOn: DateTime(2026, month, 3),
        cents: 3990,
        label: 'Telephone',
      );
    }
    await _pump(tester, money);
    await tester.tap(_offer);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recurring-match-contract-9')));
    await tester.pumpAndSettle();
    expect(
      [for (final p in money.contractPeriods.periodsOf('contract-9')) (p.dueOn.month, p.matchedCents)],
      [(10, 0), (11, 0), (12, 3990)],
    );
    expect(money.expenseSchedules, hasLength(1));
  });

  testWidgets('opened, the form proposes the business, the supplier, the amount and the day; saved, the offer goes', (
    tester,
  ) async {
    final money = DemoMoney();
    await _pump(tester, money);
    await tester.tap(_offer);
    await tester.pumpAndSettle();

    // the payer is known here: nobody is asked
    expect(find.byKey(const ValueKey('schedule-payer')), findsNothing);
    expect(find.text('3 · Opale Telecom'), findsOneWidget);
    TextField field(String key) => tester.widget<TextField>(
      find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField)),
    );
    expect(field('schedule-title').controller!.text, 'Opale Telecom');
    expect(field('schedule-amount').controller!.text, '47.90');
    // the first due dates: from the debit's day one month later, monthly
    expect(find.byKey(const ValueKey('schedule-preview')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('schedule-submit')));
    await tester.tap(find.byKey(const ValueKey('schedule-submit')));
    await tester.pumpAndSettle();

    final saved = money.expenseSchedules.single;
    expect(saved.isBusinessContract, isTrue);
    expect(saved.supplierId, 'sup-phone');
    expect(saved.amountCents, 4790);
    expect(saved.unit, ScheduleUnit.month);
    expect(DateTime(saved.startsOn.year, saved.startsOn.month, saved.startsOn.day), DateTime(2027, 1, 5));
    expect(money.createdSchedules, isEmpty, reason: 'no member outlay was scheduled');
    expect(_offer, findsNothing, reason: 'the supplier now has a contract of that amount');
  });

  group('the rule', () {
    test('the day of a debit at the end of the month is kept or brought back to a shorter month', () {
      final offer = recurringContractOffer(
        bill: _bill(),
        debitDay: DateTime(2027, 1, 31),
        schedules: const [],
        currency: 'EUR',
      );
      expect(offer!.startsOn, DateTime(2027, 2, 28));
      expect((offer.supplierId, offer.amountCents, offer.title), ('sup-phone', 4790, 'Opale Telecom'));
    });

    test('a bill in another currency than the space\'s proposes nothing', () {
      expect(
        recurringContractOffer(bill: _bill(), debitDay: DateTime(2027), schedules: const [], currency: 'CHF'),
        isNull,
      );
    });
  });
}
