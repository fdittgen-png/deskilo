// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 PR 2 -- the form of a recurring expense asks who pays. "The business pays the supplier" needs a supplier,
// asks no VAT (it is on the supplier's bills) and saves a contract of the space through its command; the list says
// the business pays it and opens its commitments, where the existing match dialog matches the supplier's bills.
// Without purchases the form asks nothing new. The command sends nothing without a supplier and reads the server's
// refusals: a value (DKX13) as refused, a second live contract of the supplier (DKX14) as one that exists,
// which the form explains in a sentence.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/application/schedule_expense.dart';
import 'package:deskilo/features/money/domain/business_contract.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/lease_commitment.dart';
import 'package:deskilo/features/money/presentation/widgets/schedule_payer_choice.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

const _phone = Supplier(id: 'sup-phone', number: '3', name: 'Opale Telecom');

/// What the sweep makes of the first contract the Demo saves: its January.
final _commitments = FakeLeaseCommitmentRepository({
  'contract-1': [
    CommitmentOccurrence(
      id: 'occ-jan',
      dueOn: DateTime(2026),
      expectedCents: 3500,
      matchedCents: 0,
    ),
  ],
});

Future<void> _pump(
  WidgetTester tester,
  DemoMoney money, {
  bool purchases = true,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository.withWorkspace();
  final ws = workspace.workspaces.first;
  workspace.workspaces[0] = ws.copyWith(
    featureFlags: {
      ...ws.featureFlags,
      'financeFaces': false,
      'services': true,
      'supplyExpenses': true,
      'purchases': purchases,
    },
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace),
        supplierRepositoryProvider.overrideWithValue(
          FakeSupplierRepository()..suppliers.add(_phone),
        ),
        leaseCommitmentRepositoryProvider.overrideWithValue(_commitments),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('My finances'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('scheduled-expenses-button')),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.byKey(const ValueKey('scheduled-expenses-button')));
  await tester.pumpAndSettle();
  await _openNew(tester);
}

/// Opens the creation form from the list of scheduled expenses.
Future<void> _openNew(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('schedule-new')));
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('schedule-new')));
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String key, String text) async {
  final field = find.byKey(ValueKey(key));
  await tester.ensureVisible(field);
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Future<void> _fillAndSubmit(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('schedule-title')),
    'Telephone and internet',
  );
  await tester.enterText(find.byKey(const ValueKey('schedule-amount')), '35');
  await tester.ensureVisible(find.byKey(const ValueKey('schedule-submit')));
  await tester.tap(find.byKey(const ValueKey('schedule-submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'the business pays the supplier: a contract of the space, listed with its commitments',
    (tester) async {
      final money = DemoMoney();
      await _pump(tester, money);
      await _choose(tester, 'schedule-payer', 'The business pays the supplier');
      expect(
        find.byKey(const ValueKey('schedule-business-hint')),
        findsOneWidget,
      );
      await _choose(tester, 'schedule-supplier', '3 · Opale Telecom');
      await _fillAndSubmit(tester);

      final saved = money.expenseSchedules.single;
      expect(saved.isBusinessContract, isTrue);
      expect(saved.supplierId, 'sup-phone');
      expect(saved.amountCents, 3500);
      expect(saved.status, ScheduleStatus.active);
      expect(
        money.createdSchedules,
        isEmpty,
        reason: 'no member outlay was scheduled',
      );
      expect(money.expenseScheduleVat, isEmpty);
      expect(find.textContaining('Paid by the business'), findsOneWidget);

      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
          .clearSnackBars();
      await tester.pumpAndSettle();
      final commitments = find.byKey(
        ValueKey('schedule-commitments-${saved.id}'),
      );
      await tester.ensureVisible(commitments);
      await tester.tap(commitments);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('What the contract expects at each due date'),
        findsOneWidget,
      );
      // its occurrence, and the existing match dialog's door
      expect(find.byKey(const ValueKey('commitment-occ-jan')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('commitment-match-add-occ-jan')),
        findsOneWidget,
      );
    },
  );

  testWidgets('the business pays but no supplier is chosen: nothing is saved', (
    tester,
  ) async {
    final money = DemoMoney();
    await _pump(tester, money);
    expect(find.byType(SchedulePayerChoice), findsOneWidget);
    await _choose(tester, 'schedule-payer', 'The business pays the supplier');
    await _fillAndSubmit(tester);
    expect(money.expenseSchedules, isEmpty);
    expect(
      find.text('A contract the business pays needs its supplier.'),
      findsOneWidget,
    );
  });

  // A person who cannot read every schedule may save a contract someone else made: the server refuses the second
  // live contract of the supplier (DKX14) and the form says why in a sentence. The Demo keeps the server's rule, so
  // saving the same contract twice here meets that refusal.
  testWidgets(
    'a second contract of the same supplier, amount and rhythm is refused with its sentence',
    (tester) async {
      final money = DemoMoney();
      await _pump(tester, money);
      await _choose(tester, 'schedule-payer', 'The business pays the supplier');
      await _choose(tester, 'schedule-supplier', '3 · Opale Telecom');
      await _fillAndSubmit(tester);
      expect(money.expenseSchedules, hasLength(1));

      // the success sentence of the first save is removed through the messenger that shows it (not the page's,
      // which shows nothing), so it no longer covers the button below and the sentence found later is the refusal's
      ScaffoldMessenger.of(tester.element(find.byType(SnackBar))).removeCurrentSnackBar();
      await tester.pump();
      await _openNew(tester);
      await _choose(tester, 'schedule-payer', 'The business pays the supplier');
      await _choose(tester, 'schedule-supplier', '3 · Opale Telecom');
      await _fillAndSubmit(tester);

      expect(
        find.text(
          'This supplier already has a contract of this amount and rhythm. Nothing was saved: '
          'its bills are matched to the contract that exists.',
        ),
        findsOneWidget,
      );
      expect(money.expenseSchedules, hasLength(1), reason: 'readback: one contract');
    },
  );

  testWidgets('a contract of the business ends from the list on the business\'s day, and its state is read back', (
    tester,
  ) async {
    final money = DemoMoney();
    await _pump(tester, money);
    await _choose(tester, 'schedule-payer', 'The business pays the supplier');
    await _choose(tester, 'schedule-supplier', '3 · Opale Telecom');
    await _fillAndSubmit(tester);
    final saved = money.expenseSchedules.single;
    expect(saved.status, ScheduleStatus.active);
    final cancel = find.byKey(ValueKey('schedule-cancel-${saved.id}'));
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await tester.pump();
    final ended = money.expenseSchedules.single;
    expect(ended.status, ScheduleStatus.ended);
    expect((ended.endsOn != null, ended.contractId, ended.nextDue), (true, saved.id, null));
  });

  test('a person\'s end never reaches a contract, and a contract\'s refusals are told apart', () async {
    final money = DemoMoney();
    final schedules = ExpenseSchedules(DemoExpenses(money));
    await schedules.contract(
      workspaceId: 'ws-1',
      draft: BusinessContractDraft(
        supplierId: 'sup-phone',
        title: 'Internet',
        amountCents: 2499,
        startsOn: DateTime(2020),
        unit: ScheduleUnit.year,
      ),
      requestId: 'r1',
    );
    final contract = money.expenseSchedules.single;
    expect(contract.occurrencesDone, greaterThan(1), reason: 'the past periods exist when the save returns');
    expect(await schedules.end(contract), isFalse);
    await expectLater(DemoExpenses(money).cancelExpenseSchedule(contract.id), throwsA(isA<PostgrestException>()));
    Future<BusinessContractChangeOutcome> change(int? cents, DateTime from) =>
        schedules.changeContract(schedule: contract, amountCents: cents, effectiveFrom: from, requestId: 'c-$cents-$from');
    expect(await change(null, DateTime(2021)), BusinessContractChangeOutcome.amount);
    expect(await change(2499, DateTime(2021)), BusinessContractChangeOutcome.amount);
    expect(await change(2999, DateTime(2021)), BusinessContractChangeOutcome.changed);
    expect(await change(3999, DateTime(2021)), BusinessContractChangeOutcome.effectiveFrom);
    expect(
      await schedules.endContract(schedule: contract, endsOn: DateTime(2022), reason: 'x' * 301, requestId: 'e1'),
      BusinessContractEndOutcome.reasonTooLong,
    );
    expect(
      await schedules.endContract(schedule: contract, endsOn: DateTime(2022), requestId: 'e2'),
      BusinessContractEndOutcome.ended,
    );
    expect([for (final s in money.expenseSchedules) s.status], everyElement(ScheduleStatus.ended));
  });

  testWidgets('without purchases the form does not ask who pays', (
    tester,
  ) async {
    final money = DemoMoney();
    await _pump(tester, money, purchases: false);
    expect(find.byType(SchedulePayerChoice), findsNothing);
    expect(find.byKey(const ValueKey('schedule-payer')), findsNothing);
    await _fillAndSubmit(tester);
    expect(money.expenseSchedules.single.isBusinessContract, isFalse);
  });

  group('the command', () {
    BusinessContractDraft draft({
      String? supplier = 'sup-phone',
      int? cents = 3500,
    }) => BusinessContractDraft(
      supplierId: supplier,
      title: 'Telephone',
      amountCents: cents,
      startsOn: DateTime.utc(2026),
      unit: ScheduleUnit.month,
    );

    test('sends nothing without a supplier or an amount, and saves once per request', () async {
      final money = DemoMoney();
      final command = ExpenseSchedules(money.expenses);
      expect(
        await command.contract(
          workspaceId: 'ws-1',
          draft: draft(supplier: null),
          requestId: 'r1',
        ),
        BusinessContractOutcome.supplierMissing,
      );
      expect(
        await command.contract(
          workspaceId: 'ws-1',
          draft: draft(cents: 0),
          requestId: 'r1',
        ),
        BusinessContractOutcome.incomplete,
      );
      expect(money.expenseSchedules, isEmpty);
      expect(
        await command.contract(
          workspaceId: 'ws-1',
          draft: draft(),
          requestId: 'r2',
        ),
        BusinessContractOutcome.saved,
      );
      expect(
        await command.contract(
          workspaceId: 'ws-1',
          draft: draft(),
          requestId: 'r2',
        ),
        BusinessContractOutcome.saved,
      );
      expect(money.expenseSchedules, hasLength(1));
    });

    test('reads the server refusal DKX13 as refused', () async {
      final command = ExpenseSchedules(_Refusing(DkCode.dkx13));
      expect(
        await command.contract(
          workspaceId: 'ws-1',
          draft: draft(),
          requestId: 'r3',
        ),
        BusinessContractOutcome.refused,
      );
    });

    test('reads the server refusal DKX14 as a live contract that exists, and the Demo refuses it too', () async {
      expect(
        await ExpenseSchedules(_Refusing(DkCode.dkx14)).contract(
          workspaceId: 'ws-1',
          draft: draft(),
          requestId: 'r4',
        ),
        BusinessContractOutcome.alreadyLive,
      );
      final money = DemoMoney();
      final command = ExpenseSchedules(money.expenses);
      expect(
        await command.contract(workspaceId: 'ws-1', draft: draft(), requestId: 'r5'),
        BusinessContractOutcome.saved,
      );
      expect(
        await command.contract(workspaceId: 'ws-1', draft: draft(), requestId: 'r6'),
        BusinessContractOutcome.alreadyLive,
      );
      expect(
        await command.contract(workspaceId: 'ws-1', draft: draft(), requestId: 'r5'),
        BusinessContractOutcome.saved,
        reason: 'the request already answered still replays its contract',
      );
      expect(
        await command.contract(workspaceId: 'ws-1', draft: draft(cents: 4500), requestId: 'r7'),
        BusinessContractOutcome.saved,
        reason: 'another amount is another contract',
      );
      expect(money.expenseSchedules, hasLength(2));
    });

    test('a schedule row reads a contract of the business', () {
      final row = {
        'id': 's1',
        'workspace_id': 'w',
        'member_id': 'm',
        'title': 'Telephone',
        'amount_cents': 3500,
        'starts_on': '2026-01-01',
        'unit': 'month',
      };
      expect(
        ExpenseSchedule.fromDb(row, contractId: 's1').isBusinessContract,
        isTrue,
      );
      expect(
        ExpenseSchedule.fromDb(row, contractId: 'lease-1').isBusinessContract,
        isFalse,
      );
      expect(ExpenseSchedule.fromDb(row).isBusinessContract, isFalse);
    });
  });
}

/// The server refusing every contract with [code].
class _Refusing extends DemoExpenses {
  _Refusing(this.code) : super(DemoMoney());

  final String code;

  @override
  Future<String> saveBusinessContract(
    String workspaceId,
    BusinessContractDraft draft, {
    required String requestId,
  }) => throw PostgrestException(message: 'the contract is refused', code: code);
}
