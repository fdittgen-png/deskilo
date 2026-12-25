// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A recurring cost started for a supplier with a running contract: that contract is offered first, and choosing it
// leads to matching instead of a second contract.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/features/money/application/recurring_cost_matching.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart' show BankBillProposal;
import 'package:deskilo/features/money/domain/business_contract.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/lease_commitment.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/recurring_cost.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_bill_period.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/presentation/widgets/recurring_cost_existing.dart';
import 'package:deskilo/features/money/presentation/widgets/recurring_cost_form.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/expense_schedule_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'purchase_bill_form_kit.dart';

/// The day of these tests: six months after the first bill of the telephone.
final _now = DateTime(2026, 12, 21, 10);

/// The contracts of the business and their periods, with the telephone of 24.99 since 22 June.
class _Books {
  _Books() : money = DemoMoney(clock: () => _now);

  final DemoMoney money;
  final purchases = BillPurchases();

  /// Enters the contract [title] of [cents] with the supplier of the bill form.
  Future<void> contract(String title, int cents, {DateTime? until}) => money.expenses.saveBusinessContract(
    'ws-1',
    BusinessContractDraft(
      supplierId: 's-1',
      title: title,
      amountCents: cents,
      startsOn: DateTime(2026, 6, 22),
      unit: ScheduleUnit.month,
      endsOn: until,
    ),
    requestId: title,
  );

  /// The periods of the contract [title], the earliest first.
  List<CommitmentOccurrence> periods(String title) =>
      money.contractPeriods.periodsOf(money.expenseSchedules.firstWhere((s) => s.title == title).id);

  /// The months of [title] a bill was matched to.
  List<int> matched(String title) => [
    for (final p in periods(title))
      if (p.state == CommitmentState.matched) p.dueOn.month,
  ];

  /// What the pages read, for a person who manages the purchases.
  List<Override> get overrides {
    final workspace = FakeWorkspaceRepository.withWorkspace().workspaces.first;
    return [
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.purchases, WorkspaceFeature.scheduledExpenses}),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.managePurchases}),
      currentWorkspaceProvider.overrideWith((ref) async => workspace),
      businessChargesVatProvider.overrideWithValue(false), // these tests are not about the tax of a line
      expenseRepositoryProvider.overrideWithValue(money.expenses),
      leaseCommitmentRepositoryProvider.overrideWithValue(money.contractPeriods),
    ];
  }
}

/// Contracts that are not read the first time.
class _UnreadOnce extends RunningCosts {
  _UnreadOnce(super._expenses);

  var _asked = 0;

  @override
  Future<List<RecurringCost>> runningOf(String workspaceId, String supplierId) async =>
      _asked++ == 0 ? throw StateError('offline') : await super.runningOf(workspaceId, supplierId);
}

/// The periods of a contract on several pages, the newest first, and how many pages were read.
class _Pages extends FakeLeaseCommitmentRepository {
  _Pages(this.pages);

  final List<List<CommitmentOccurrence>> pages;
  int read = 0;

  @override
  Future<CommitmentPage> fetchCommitments(String workspaceId, String leaseId, {DateTime? before}) async {
    final page = pages[read++];
    return CommitmentPage(occurrences: page, nextBefore: read < pages.length ? page.last.dueOn : null);
  }
}

/// A debit of [cents] on [day] to the supplier of the bill form.
BankBillProposal _debit(DateTime day, {int cents = 2499}) =>
    BankBillProposal(lineId: 'l-${day.month}', grossCents: cents, day: day, counterpartyName: 'Agence Numa');

/// Pumps a page that starts a recurring cost from the [debit].
Future<void> _pumpDebit(WidgetTester tester, _Books books, BankBillProposal debit, {
  Size size = const Size(1440, 900),
  double scale = 1,
  List<Override> more = const [],
}) async {
  await pumpBill(
    tester,
    Consumer(
      builder: (context, ref, _) {
        ref.watch(currentWorkspaceProvider); // as on every page: the business is read before anybody presses
        return TextButton(
          key: const ValueKey('start'),
          onPressed: () => RecurringCostFlow(ref).addFrom(context, 'ws-1', debit),
          child: const Text('start'),
        );
      },
    ),
    purchases: books.purchases,
    size: size,
    scale: scale,
    overrides: [...books.overrides, ...more],
  );
  await tapBill(tester, 'start');
}

/// Opens the form of a new bill from the [debit].
Future<void> _openBill(WidgetTester tester, _Books books, BankBillProposal debit) => openNewBill(
  tester,
  purchases: books.purchases,
  overrides: books.overrides,
  open: (context) {
    ProviderScope.containerOf(context).listen(currentWorkspaceProvider, (_, _) {});
    unawaited(showPurchaseBillDialog(context, 'ws-1', proposal: debit));
  },
);

/// What [key] names.
Finder _key(String key) => find.byKey(ValueKey(key));

/// Presses the offer to match to a contract of [amount].
Future<void> _matchTo(WidgetTester tester, String title, String amount) async {
  await tester.tap(find.textContaining(RegExp('Match to $title, .*${RegExp.escape(amount)}')));
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size, scale) in [('phone', const Size(390, 844), 2.0), ('desk', const Size(1440, 900), 1.0)]) {
    testWidgets('$name: debits of 22 October and 23 November each settle their own month of the running contract', (tester) async {
      final books = _Books();
      await books.contract('Telephone', 2499);
      expect(books.periods('Telephone'), hasLength(6));
      for (final day in [DateTime(2026, 10, 22), DateTime(2026, 11, 23)]) {
        await _pumpDebit(tester, books, _debit(day), size: size, scale: scale);
        expect(find.textContaining('already has a running contract'), findsOneWidget);
        await _matchTo(tester, 'Telephone', '24.99');
        expect(_key('purchase-bill-period'), findsOneWidget);
        expect(_key('purchase-bill-recurring'), findsNothing, reason: 'the bill has its contract');
        await dateBill(tester, 'purchase-invoice-date', '20/10/2026');
        await tapBill(tester, 'purchase-save');
        expect(_key('purchase-save'), findsNothing);
        expect(tester.takeException(), isNull);
      }
      expect(books.matched('Telephone'), [10, 11]);
      final bills = await books.purchases.fetchPurchases('ws-1');
      expect({for (final b in bills) b.state}, {PurchaseState.pending});
      expect(books.money.expenseSchedules, hasLength(1), reason: 'no second contract');
    });
  }

  testWidgets('two subscriptions of one supplier are both offered; an ended contract is not; another one goes on to the form', (
    tester,
  ) async {
    final books = _Books();
    await books.contract('Telephone', 2499);
    await books.contract('Internet', 3999);
    await books.contract('Fax', 999, until: DateTime(2026, 7, 22));
    await _pumpDebit(tester, books, _debit(DateTime(2026, 12, 3), cents: 1500));
    expect(find.textContaining('Match to Telephone'), findsOneWidget);
    expect(find.textContaining('Match to Internet'), findsOneWidget);
    expect(find.textContaining('Match to Fax'), findsNothing);
    await tapBill(tester, 'recurring-another');
    expect(_key('schedule-title'), findsOneWidget);
    await tapBill(tester, 'schedule-submit');
    expect(books.money.expenseSchedules, hasLength(4));
  });

  testWidgets('on a narrow phone with large text the question and the notice after the save fit', (tester) async {
    final books = _Books();
    await books.contract('Telephone and internet of the reception and of the whole second floor', 2499);
    for (final open in [
      (BuildContext context) => unawaited(askRunningCost(context, recurringCosts(books.money.expenseSchedules))),
      (BuildContext context) => unawaited(tellBillNotMatched(context)),
    ]) {
      await pumpBill(
        tester,
        Builder(builder: (context) => TextButton(key: const ValueKey('open'), onPressed: () => open(context), child: const Text('open'))),
        purchases: books.purchases,
        size: const Size(320, 640),
        scale: 2,
      );
      await tapBill(tester, 'open');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(TextButton).last);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    }
  });

  testWidgets('cancelling the question opens nothing', (tester) async {
    final books = _Books();
    await books.contract('Telephone', 2499);
    await _pumpDebit(tester, books, _debit(DateTime(2026, 10, 22)));
    await tapBill(tester, 'recurring-match-cancel');
    expect(_key('schedule-title'), findsNothing);
    expect(_key('purchase-save'), findsNothing);
  });

  testWidgets('from the form of a bill: the chosen month is said, and the saved bill is sent and matched to it', (tester) async {
    final books = _Books();
    await books.contract('Telephone', 2499);
    await _openBill(tester, books, _debit(DateTime(2026, 9, 24)));
    await dateBill(tester, 'purchase-invoice-date', '22/09/2026');
    await tapBill(tester, 'purchase-bill-recurring');
    await _matchTo(tester, 'Telephone', '24.99');
    expect(find.descendant(of: _key('purchase-bill-period'), matching: find.textContaining('Telephone of September')), findsOneWidget);
    // taken back and chosen again: nothing is written before the save
    await tapBill(tester, 'purchase-bill-period-drop');
    expect(_key('purchase-bill-period'), findsNothing);
    await tapBill(tester, 'purchase-bill-recurring');
    await _matchTo(tester, 'Telephone', '24.99');
    expect(books.matched('Telephone'), isEmpty);
    await tapBill(tester, 'purchase-save');
    expect(books.matched('Telephone'), [9]);
  });

  testWidgets('a bill with two lines is saved and not matched, and the person reads what to do', (tester) async {
    final books = _Books();
    await books.contract('Telephone', 2499);
    await _openBill(tester, books, _debit(DateTime(2026, 9, 24)));
    await dateBill(tester, 'purchase-invoice-date', '22/09/2026');
    await tapBill(tester, 'purchase-bill-recurring');
    await _matchTo(tester, 'Telephone', '24.99');
    await tapBill(tester, 'purchase-add-line');
    await tester.enterText(find.descendant(of: _key('purchase-gross-1'), matching: find.byType(EditableText)), '5.00');
    await tester.pumpAndSettle();
    await tapBill(tester, 'purchase-save');
    expect(books.purchases.sent, hasLength(1));
    expect(books.matched('Telephone'), isEmpty);
    expect(_key('purchase-not-matched'), findsOneWidget);
    await tapBill(tester, 'purchase-not-matched-close');
    expect(_key('purchase-save'), findsNothing, reason: 'the bill is saved');
  });

  testWidgets('contracts that cannot be read open nothing and are said; the next press asks', (tester) async {
    final books = _Books();
    await books.contract('Telephone', 2499);
    final unread = _UnreadOnce(books.money.expenses);
    await _pumpDebit(tester, books, _debit(DateTime(2026, 10, 22)), more: [runningCostsProvider.overrideWithValue(unread)]);
    expect(find.textContaining('running contracts could not be read'), findsOneWidget);
    expect(_key('schedule-title'), findsNothing);
    await tapBill(tester, 'start');
    expect(find.textContaining('Match to Telephone'), findsOneWidget);
  });

  test('the older pages are read until none can hold a nearer open period', () async {
    CommitmentOccurrence period(int year, int month, {bool matched = false}) => CommitmentOccurrence(
      id: '$year-$month',
      dueOn: DateTime(year, month, 22),
      expectedCents: 2499,
      matchedCents: matched ? 2499 : 0,
    );
    final pages = _Pages([
      [period(2026, 12), period(2026, 11)],
      [period(2026, 6, matched: true), period(2026, 5)],
      [period(2025, 12)],
    ]);
    final schedules = _Books();
    await schedules.contract('Telephone', 2499);
    final cost = recurringCosts(schedules.money.expenseSchedules).single;
    final near = await RecurringCostMatching(BillPurchases(), pages).openPeriod(cost, DateTime(2026, 6, 23));
    expect((near?.id, pages.read), ('2026-5', 2));
  });

  testWidgets('when every period has its bill, that is said and nothing opens', (tester) async {
    final books = _Books();
    await books.contract('Telephone', 2499);
    await books.money.contractPeriods.matchCommitments(
      'ws-1',
      CommitmentMatchCommand(
        purchaseId: 'p',
        revision: 0,
        allocations: [for (final p in books.periods('Telephone')) CommitmentAllocation(occurrenceId: p.id, lineNo: 1, cents: 2499)],
        requestId: 'all',
      ),
    );
    await _pumpDebit(tester, books, _debit(DateTime(2026, 10, 22)));
    await _matchTo(tester, 'Telephone', '24.99');
    expect(find.textContaining('already has its bill'), findsOneWidget);
    expect(_key('purchase-save'), findsNothing);
  });
}
