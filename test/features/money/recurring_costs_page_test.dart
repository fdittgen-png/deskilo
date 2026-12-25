// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page "Recurring costs": who finds it, what it lists, the record beside or over the list, a new price and an end with
// every refusal (showRecurringPriceSheet, showRecurringEndSheet), and the form opened from here -- on a phone with large
// text and at the desk.
@Timeout(Duration(seconds: 90))
library;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/navigation/list_detail_route.dart';
import 'package:deskilo/features/money/domain/business_contract.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/presentation/screens/recurring_costs_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/recurring_cost_entry.dart';
import 'package:deskilo/features/money/presentation/widgets/recurring_cost_record.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _phone = Size(390, 844);
const _desk = Size(1600, 1000);
final _today = kTestNow;

/// The first of the month [months] from this one.
DateTime _month(int months) => DateTime(_today.year, _today.month + months);

/// A contract of the business with Opale.
ExpenseSchedule _contract(
  String id,
  String title, {
  int cents = 2499,
  ScheduleStatus status = ScheduleStatus.active,
  String? contract,
  String member = 'member-1',
}) => ExpenseSchedule(
  id: id,
  workspaceId: 'ws-1',
  memberId: member,
  title: title,
  amountCents: cents,
  startsOn: _month(-3),
  unit: ScheduleUnit.month,
  status: status,
  endsOn: status == ScheduleStatus.ended ? _month(-1) : null,
  nextDue: _month(1),
  supplierId: 'opale',
  contractId: contract ?? id,
);

/// The server as the test wants it: refusing with a code and a detail, not reached, or silent about what it was sent.
class _Server extends DemoExpenses {
  _Server(this.schedules) : super(DemoMoney());

  final List<ExpenseSchedule> schedules;

  /// Thrown by the next command or read; null: it answers.
  Exception? failure;
  bool readFails = false;
  final prices = <(int, DateTime)>[];
  final ends = <(DateTime, String)>[];
  final saved = <BusinessContractDraft>[];

  /// Refuses as the server does, naming the field.
  void refuse(String code, [String? detail]) => failure = PostgrestException(message: 'refused', code: code, details: detail);

  @override
  Future<List<ExpenseSchedule>> fetchExpenseSchedules(String workspaceId) async =>
      readFails ? throw Exception('offline') : [...schedules];

  @override
  Future<BusinessContractChanged> changeBusinessContract(
    String workspaceId, {
    required String scheduleId,
    required int amountCents,
    required DateTime effectiveFrom,
    required String requestId,
  }) async {
    if (failure case final f?) throw f;
    prices.add((amountCents, effectiveFrom));
    return BusinessContractChanged(id: 'n', contractId: scheduleId, previousId: scheduleId, effectiveFrom: effectiveFrom);
  }

  @override
  Future<BusinessContractEnded> endBusinessContract(
    String workspaceId, {
    required String scheduleId,
    required DateTime endsOn,
    required String reason,
    required String requestId,
  }) async {
    if (failure case final f?) throw f;
    ends.add((endsOn, reason));
    return BusinessContractEnded(id: scheduleId, contractId: scheduleId, endsOn: endsOn, removed: 0);
  }

  @override
  Future<String> saveBusinessContract(String workspaceId, BusinessContractDraft draft, {required String requestId}) async {
    if (failure case final f?) throw f;
    saved.add(draft);
    return 'new';
  }
}

/// The Demo's money with [server] behind the expenses.
class _Money extends DemoMoney {
  _Money(this.server);

  final _Server server;

  @override
  DemoExpenses get expenses => server;
}

/// Pumps the page at [size] over [server], at [at].
Future<void> _open(WidgetTester tester, _Server server, Size size, {String at = '/money/recurring-costs'}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  final ws = workspace.workspaces.first;
  workspace.workspaces[0] = ws.copyWith(
    featureFlags: {...ws.featureFlags, 'supplyExpenses': true, 'purchases': true, 'scheduledExpenses': true},
  );
  await pumpApp(
    tester,
    null,
    size: size,
    textScale: size == _phone ? 2 : null,
    overrides: [
      ...standardTestOverrides(money: _Money(server), workspace: workspace),
      supplierRepositoryProvider.overrideWithValue(
        FakeSupplierRepository()..suppliers.add(_opale),
      ),
      leaseCommitmentRepositoryProvider.overrideWithValue(FakeLeaseCommitmentRepository()),
    ],
    router: GoRouter(
      initialLocation: at,
      routes: [
        GoRoute(
          path: '/money/recurring-costs',
          builder: (_, _) => const RecurringCostsScreen(),
          routes: [
            GoRoute(
              path: ':id',
              pageBuilder: (context, state) => recordPage(context, state, (id) => RecurringCostRecord(costId: id)),
            ),
          ],
        ),
      ],
    ),
  );
  await tester.pumpAndSettle();
}

/// The supplier every contract here is with.
const _opale = Supplier(id: 'opale', number: 'S-1', name: 'Opale');

/// Taps what [key] names, brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  // a field that is being typed in scrolls itself back into view
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The text field inside what [key] names.
Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)).first;

void main() {
  testWidgets('the entry: who manages sees the button, an owner what to switch on, others nothing', (tester) async {
    Future<void> show({required bool manage, required bool on, required bool owner}) => pumpApp(
      tester,
      Scaffold(body: Column(children: recurringCostEntry(manage: manage, on: on, owner: owner))),
    );
    final button = find.byKey(const ValueKey('recurring-costs-button'));
    final line = find.byKey(const ValueKey('recurring-costs-off'));
    await show(manage: true, on: true, owner: false);
    expect(button, findsOneWidget);
    await show(manage: true, on: false, owner: true);
    expect(button, findsNothing);
    expect(line, findsOneWidget);
    expect(find.textContaining('Scheduled expenses'), findsOneWidget);
    for (final (manage, on) in [(true, false), (false, false), (false, true)]) {
      await show(manage: manage, on: on, owner: false);
      expect(button, findsNothing);
      expect(line, findsNothing);
    }
  });

  for (final (name, size) in [('phone', _phone), ('desk', _desk)]) {
    testWidgets('$name: lists the running contracts, the ended behind a filter, and says where rents are', (tester) async {
      await _open(
        tester,
        _Server([
          _contract('net', 'Internet'),
          _contract('old', 'Old line', status: ScheduleStatus.ended),
          _contract('rent', 'Rent', contract: 'lease'),
        ]),
        size,
      );
      expect(find.text('Internet'), findsWidgets);
      expect(find.text('Old line'), findsNothing);
      expect(find.text('Rent'), findsNothing);
      expect(find.byKey(const ValueKey('recurring-costs-rent')), findsOneWidget);
      expect(find.textContaining('Opale'), findsWidgets);
      await _tap(tester, 'records-chip-ended');
      expect(find.text('Old line'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: an entry opens its record; a new price keeps what was typed until the server has it', (tester) async {
      final server = _Server([_contract('net', 'Internet')]);
      await _open(tester, server, size);
      await tester.tap(find.text('Internet').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('recurring-cost-state')), findsOneWidget);
      await _tap(tester, 'recurring-cost-new-price');
      expect(find.byKey(const ValueKey('recurring-price-counts')), findsOneWidget);
      await tester.enterText(_field('recurring-price-amount'), '29.99');

      Future<void> refused(String sentence) async {
        await _tap(tester, 'recurring-price-save');
        expect(find.textContaining(sentence), findsWidgets);
        expect(tester.widget<EditableText>(_field('recurring-price-amount')).controller.text, '29.99');
      }

      server.refuse(DkCode.dkx13, 'amount');
      await refused('differs from the price');
      server.refuse(DkCode.dkx13, 'effective_from');
      await refused('already matched to a bill');
      server.refuse(DkCode.dkx14);
      await refused('Another running contract');
      server.refuse(DkCode.dkx13, 'schedule');
      await refused('cannot be changed here');
      server.failure = Exception('offline');
      await refused('try again');
      server.failure = null;
      await _tap(tester, 'recurring-price-save');
      expect(server.prices, [(2999, _month(1))]);
      expect(find.byKey(const ValueKey('recurring-price-save')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: an end proposes today, its reason may stay empty, a refusal keeps the form', (tester) async {
      final server = _Server([_contract('net', 'Internet')]);
      await _open(tester, server, size, at: '/money/recurring-costs/net');
      await _tap(tester, 'recurring-cost-end');
      await tester.enterText(_field('recurring-end-reason'), 'x' * 301);
      await _tap(tester, 'recurring-end-save');
      expect(find.text('At most 300 characters.'), findsOneWidget);
      await tester.enterText(_field('recurring-end-reason'), '');
      server.refuse(DkCode.dkx13, 'schedule');
      await _tap(tester, 'recurring-end-save');
      expect(find.byKey(const ValueKey('recurring-refused')), findsOneWidget);
      server.failure = Exception('offline');
      await _tap(tester, 'recurring-end-save');
      expect(find.byKey(const ValueKey('recurring-end-save')), findsOneWidget);
      server.failure = null;
      await _tap(tester, 'recurring-end-save');
      expect(server.ends.single.$2, '');
      expect(DateUtils.isSameDay(server.ends.single.$1, _today), isTrue);
    });

    testWidgets('$name: nothing yet says what the page is for; its button opens the form without the payer', (tester) async {
      final server = _Server([]);
      await _open(tester, server, size);
      expect(find.textContaining('what the business pays its suppliers regularly'), findsOneWidget);
      await _tap(tester, 'recurring-cost-first');
      expect(find.byKey(const ValueKey('schedule-title')), findsOneWidget);
      expect(find.byKey(const ValueKey('schedule-payer')), findsNothing);
      expect(find.textContaining('validat'), findsNothing);
      await tester.enterText(_field('schedule-title'), 'Internet');
      await tester.enterText(_field('schedule-amount'), '24.99');
      await _tap(tester, 'schedule-submit');
      // refused for its missing supplier: the form is back with what was typed
      expect(server.saved, isEmpty);
      expect(find.text('24.99'), findsOneWidget);
      expect(find.byKey(const ValueKey('schedule-supplier-new')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the help of the page and of its form opens the guide at the recurring costs', (tester) async {
    await _open(tester, _Server([]), _phone);
    // the sheet lies over the page: each step reads the symbols of what is on top
    List<String?> anchors() => [for (final dot in tester.widgetList<HelpDot>(find.byType(HelpDot).hitTestable())) dot.anchor];
    expect(anchors(), ['user.money.purchases.recurring']);
    await _tap(tester, 'recurring-cost-first');
    expect(anchors(), ['user.money.purchases.recurring']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed read is said and read again', (tester) async {
    final server = _Server([_contract('net', 'Internet')])..readFails = true;
    await _open(tester, server, _desk);
    expect(find.byKey(const ValueKey('recurring-costs-empty')), findsNothing);
    server.readFails = false;
    await tester.tap(find.text('Try again').first);
    await tester.pumpAndSettle();
    expect(find.text('Internet'), findsWidgets);
  });
}
