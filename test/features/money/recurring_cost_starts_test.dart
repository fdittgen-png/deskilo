// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a recurring cost the business pays: what it proposes, how it ends, which past periods it announces, and the
// places it is opened from with the facts known there.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart' show BankBillProposal;
import 'package:deskilo/features/money/domain/business_contract.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/schedule_cadence.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/presentation/widgets/recurring_cost_form.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/expense_schedule_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'purchase_bill_form_kit.dart';

/// The day of these tests: six months after the first bill of the telephone.
final _now = DateTime(2026, 12, 21, 10);

/// A contract as the form sends it.
BusinessContractDraft _draft(DateTime from, ScheduleUnit unit, {int every = 1, int? times, DateTime? until}) =>
    BusinessContractDraft(
      supplierId: 's',
      title: 'Telephone',
      amountCents: 2499,
      startsOn: from,
      unit: unit,
      every: every,
      repeatCount: times,
      endsOn: until,
    );

/// The rhythm of [d].
ScheduleRhythm _rhythm(BusinessContractDraft d) =>
    (startsOn: d.startsOn, unit: d.unit, every: d.every, repeatCount: d.repeatCount, endsOn: d.endsOn);

/// Opens the flow of a new recurring cost as [facts] known at some place say.
class _Start extends ConsumerWidget {
  const _Start(this.facts);

  final RecurringCostFacts facts;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      TextButton(onPressed: () => RecurringCostFlow(ref).add(context, facts: facts), child: const Text('start'));
}

/// Pumps [body] for a person who manages the purchases, on the day of these tests, over [money].
Future<void> _pump(WidgetTester tester, DemoMoney money, Widget body, {Size size = const Size(1200, 1400), double scale = 1, bool may = true}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository.withWorkspace().workspaces.first;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
        enabledFeaturesSyncProvider.overrideWithValue(const {
          WorkspaceFeature.purchases,
          WorkspaceFeature.scheduledExpenses,
          WorkspaceFeature.supplyExpenses,
        }),
        myPermissionsProvider.overrideWithValue({if (may) WorkspacePermission.managePurchases}),
        currentWorkspaceProvider.overrideWith((ref) async => workspace),
        expenseRepositoryProvider.overrideWithValue(money.expenses),
        scheduleSuppliersProvider(workspace.id).overrideWith((ref) async => const [_opale]),
        suppliersProvider(workspace.id).overrideWith((ref) async => const [_opale]),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              // as on every page: the business is read before anybody presses
              ref.watch(currentWorkspaceProvider);
              return body;
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The supplier of these tests.
const _opale = Supplier(id: 'opale', number: '3', name: 'Opale Telecom');

/// The supplier of the bill's form.
const _billed = Supplier(id: 's-1', number: '401', name: 'Agence Numa');

/// What [key] names.
Finder _key(String key) => find.byKey(ValueKey(key));

/// The text typed in the field [key] names.
String _text(WidgetTester tester, String key) =>
    tester.widget<EditableText>(find.descendant(of: _key(key), matching: find.byType(EditableText)).first).controller.text;

/// Taps what [key] names, brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Chooses how the cost ends.
Future<void> _ending(WidgetTester tester, String label) async {
  await _tap(tester, 'schedule-ending');
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  test('the past periods the form announces are the ones a save writes', () async {
    final cases = {
      _draft(DateTime(2026, 6, 22), ScheduleUnit.month): 6,
      _draft(DateTime(2026, 6, 21), ScheduleUnit.month): 7, // today's own period counts
      _draft(DateTime(2026, 8, 31), ScheduleUnit.month): 4,
      _draft(DateTime(2026, 6, 22), ScheduleUnit.month, times: 4): 4,
      _draft(DateTime(2026, 6, 22), ScheduleUnit.month, until: DateTime(2026, 9, 22)): 4,
      _draft(DateTime(2026, 3, 22), ScheduleUnit.month, every: 3): 3,
      _draft(DateTime(2026, 12), ScheduleUnit.week): 3,
      _draft(DateTime(2027, 1, 5), ScheduleUnit.month): 0,
    };
    for (final MapEntry(key: draft, value: count) in cases.entries) {
      final money = DemoMoney(clock: () => _now);
      await money.expenses.saveBusinessContract('ws-1', draft, requestId: 'r');
      final past = schedulePastPeriods(_rhythm(draft), today: _now);
      expect(past?.count ?? 0, count, reason: '${draft.toJson()}');
      expect(money.expenseSchedules.single.occurrencesDone, count, reason: '${draft.toJson()}');
    }
  });

  test('the first and the last past period are named, and the next dates follow today', () {
    final rhythm = (startsOn: DateTime(2026, 6, 22), unit: ScheduleUnit.month, every: 1, repeatCount: 8, endsOn: null);
    final past = schedulePastPeriods(rhythm, today: _now)!;
    expect((past.first, past.last), (DateTime(2026, 6, 22), DateTime(2026, 11, 22)));
    expect(scheduleDatesAfter(rhythm, today: _now), [DateTime(2026, 12, 22), DateTime(2027, 1, 22)]);
  });

  /// The telephone as an open bill or a debit tells it.
  final telephone = (supplierId: 'opale', title: 'Telephone', amountCents: 2499, startsOn: DateTime(2026, 6, 22));

  for (final (name, size, scale) in [('phone', const Size(390, 844), 2.0), ('desk', const Size(1200, 1400), 1.0)]) {
    testWidgets('$name: the known facts are filled in, six past periods are announced, and the save writes them', (tester) async {
      final money = DemoMoney(clock: () => _now);
      await _pump(tester, money, _Start(telephone), size: size, scale: scale);
      await tester.tap(find.text('start'));
      await tester.pumpAndSettle();
      expect((_text(tester, 'schedule-title'), _text(tester, 'schedule-amount')), ('Telephone', '24.99'));
      expect(_text(tester, 'schedule-every'), '1');
      expect(_key('schedule-payer'), findsNothing);
      expect(find.textContaining('validat'), findsNothing);
      // it goes on until somebody ends it: neither a count nor a last day is asked
      expect(_key('schedule-times'), findsNothing);
      expect(_key('schedule-ends-tile'), findsNothing);
      expect(find.textContaining('6 past periods will be expected once you save'), findsOneWidget);
      final next = appFormatOf(tester.element(_key('schedule-preview'))).dates(DateShape.date).format(DateTime(2026, 12, 22));
      expect(find.textContaining(next), findsOneWidget);
      await _tap(tester, 'schedule-submit');
      final saved = money.expenseSchedules.single;
      expect((saved.occurrencesDone, saved.repeatCount, saved.endsOn), (6, null, null));
      expect(saved.nextDue, DateTime(2026, 12, 22));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a count or a last day is asked once chosen, and only what is chosen is sent', (tester) async {
    final money = DemoMoney(clock: () => _now);
    await _pump(tester, money, _Start(telephone));
    await tester.tap(find.text('start'));
    await tester.pumpAndSettle();
    await _ending(tester, 'On a day');
    expect(_key('schedule-ends-tile'), findsOneWidget);
    await _tap(tester, 'schedule-submit'); // no day given: the form stays
    expect(money.expenseSchedules, isEmpty);
    expect(_key('schedule-title'), findsOneWidget);
    await _ending(tester, 'After a number of times');
    await _tap(tester, 'schedule-submit'); // no number given: said under the field
    expect(money.expenseSchedules, isEmpty);
    expect(find.text('A whole number from 1 to 500.'), findsOneWidget);
    await tester.enterText(find.descendant(of: _key('schedule-times'), matching: find.byType(EditableText)), '4');
    await tester.pumpAndSettle();
    expect(find.textContaining('4 past periods will be expected'), findsOneWidget);
    await _ending(tester, 'When you end it');
    await _tap(tester, 'schedule-submit');
    expect(money.expenseSchedules.single.repeatCount, isNull);
  });

  testWidgets('"This comes back regularly" is offered only to who manages the purchases', (tester) async {
    Widget button() => RecurringCostStart(keyName: 'start-here', facts: () => telephone);
    await _pump(tester, DemoMoney(clock: () => _now), button(), may: false);
    expect(_key('start-here'), findsNothing);
    await _pump(tester, DemoMoney(clock: () => _now), button());
    await _tap(tester, 'start-here');
    expect(_text(tester, 'schedule-title'), 'Telephone');
  });

  testWidgets('from an open debit: the supplier its payee names, its amount and its day', (tester) async {
    final money = DemoMoney(clock: () => _now);
    final debit = BankBillProposal(
      lineId: 'l',
      grossCents: 2499,
      day: DateTime(2026, 10, 22),
      counterpartyName: 'OPALE TELECOM',
    );
    await _pump(
      tester,
      money,
      Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => RecurringCostFlow(ref).addFrom(context, 'ws-1', debit),
          child: const Text('start'),
        ),
      ),
    );
    await tester.tap(find.text('start'));
    await tester.pumpAndSettle();
    expect(find.text('3 · Opale Telecom'), findsOneWidget);
    expect(_text(tester, 'schedule-amount'), '24.99');
    expect(find.textContaining('2 past periods will be expected'), findsOneWidget);
    await _tap(tester, 'schedule-submit');
    expect(money.expenseSchedules.single.startsOn, DateTime(2026, 10, 22));
  });

  testWidgets('from the form of a bill: its supplier and its total', (tester) async {
    final money = DemoMoney(clock: () => _now);
    final workspace = FakeWorkspaceRepository.withWorkspace().workspaces.first;
    await openNewBill(
      tester,
      purchases: BillPurchases(),
      overrides: [
        enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.purchases, WorkspaceFeature.scheduledExpenses}),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.managePurchases}),
        currentWorkspaceProvider.overrideWith((ref) async => workspace),
        expenseRepositoryProvider.overrideWithValue(money.expenses),
        scheduleSuppliersProvider(workspace.id).overrideWith((ref) async => const [_billed]),
      ],
      open: (context) {
        ProviderScope.containerOf(context).listen(currentWorkspaceProvider, (_, _) {});
        unawaited(
          showPurchaseBillDialog(
            context,
            'ws',
            proposal: BankBillProposal(lineId: 'l', grossCents: 4990, day: DateTime(2026, 11, 3), counterpartyName: _billed.name),
          ),
        );
      },
    );
    // the bill has a date of its own; the cost still starts on the day it was debited
    await dateBill(tester, 'purchase-invoice-date', '11/01/2026');
    await _tap(tester, 'purchase-bill-recurring');
    expect((_text(tester, 'schedule-title'), _text(tester, 'schedule-amount')), ('Agence Numa', '49.90'));
    await _tap(tester, 'schedule-submit');
    expect(money.expenseSchedules.single.supplierId, 's-1');
    expect(money.expenseSchedules.single.startsOn, DateTime(2026, 11, 3));
    expect(_key('purchase-save'), findsOneWidget, reason: 'the bill is still being entered');
  });
}
