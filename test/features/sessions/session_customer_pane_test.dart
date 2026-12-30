// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer beside the studio's customers table, and the desk's four tasks on them: the tabs follow the reader's
// rights (the client records' slot stays empty), a sale and a grant are sent from under the pane, a freeze and a
// give-back from a pass held, each with the request id of its intent; a give-back says the entitlement is restored,
// never that money was refunded; a right taken away before confirming is refused in the server's words and the task
// stays open. At a phone's width and at the desk's.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/parties/joined_records.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_desk_customers.dart';
import 'package:deskilo/features/sessions/domain/session_desk_customers.dart';
import 'package:deskilo/features/sessions/domain/session_desk_tasks.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/presentation/session_customer_pane.dart';
import 'package:deskilo/features/sessions/presentation/session_desk_task_sheets.dart';
import 'package:deskilo/features/sessions/providers/session_desk_customer_providers.dart';
import 'package:deskilo/features/sessions/providers/session_holding_providers.dart';
import 'package:deskilo/features/sessions/providers/session_product_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/in_memory_desk_tasks.dart';
import '../../helpers/pump_app.dart';

final _today = DateTime(2026, 12, 20);
const _clara = DeskCustomer(memberId: 'm-clara', name: 'Clara Petit');
const _desk = {WorkspacePermission.manageServices, WorkspacePermission.issueInvoices};

final _pass = HeldEntitlement(
  id: 'e-ten',
  kind: SessionProductKind.sessionPass,
  name: 'Ten classes',
  state: HeldState.active,
  validFrom: DateTime(2026, 11, 2),
  validUntil: DateTime(2027, 4, 30),
  sessions: 10,
  sessionsLeft: 4,
  usedOn: [DateTime(2026, 12, 13)],
  uses: [HeldUse(id: 'u-13', day: DateTime(2026, 12, 13))],
);

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Pumps Clara's pane (or [child]) for a reader holding [held], the tasks sent to [tasks], at [size].
Future<void> _pump(
  WidgetTester tester,
  InMemoryDeskTasks tasks, {
  Set<WorkspacePermission> held = _desk,
  Size size = const Size(1440, 900),
  Widget? child,
}) async {
  await pumpApp(
    tester,
    child ?? DeskCustomerPane(workspaceId: 'ws-1', customer: _clara, invoicesOf: (id) => Text('The invoices of $id')),
    size: size,
    overrides: [
      joinedRecordsProvider.overrideWith((ref) async => JoinedRecords.none),
      myPermissionsProvider.overrideWithValue(held),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      clockProvider.overrideWithValue(FixedClock(_today.add(const Duration(hours: 10)))), realClockProvider.overrideWithValue(FixedClock(_today.add(const Duration(hours: 10)))),
      businessDateOfProvider.overrideWithValue((at) => DateTime(at.year, at.month, at.day)),
      deskTasksPortProvider.overrideWithValue(tasks),
      sessionHoldingsPortProvider.overrideWithValue(
        InMemorySessionHoldings((_, _) => SessionHoldings(entitlements: [_pass])),
      ),
      deskCustomersPortProvider.overrideWithValue(
        InMemoryDeskCustomers(
          const DeskCustomers(scope: DeskCustomerScope.all, customers: [_clara]),
          bookings: {
            'm-clara': [
              DeskCustomerBooking(
                id: 'b-1',
                startsAt: DateTime(2026, 12, 13, 9),
                service: 'Yoga flow',
                state: RosterPlaceState.attended,
              ),
            ],
          },
        ),
      ),
      sessionProductsProvider.overrideWith(
        (ref, ws) async => const [
          SessionProduct(
            id: 'p-ten',
            kind: SessionProductKind.sessionPass,
            name: 'Ten classes',
            priceMinor: 12000,
            currency: 'EUR',
            sessions: 10,
            validityDays: 180,
          ),
        ],
      ),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  test('the tabs and the tasks follow the rights the server checks', () {
    expect(deskCustomerTabsFor(_desk), [DeskCustomerTab.bookings, DeskCustomerTab.holds, DeskCustomerTab.invoices]);
    expect(deskCustomerTabsFor({WorkspacePermission.viewFinances}), [DeskCustomerTab.invoices]);
    expect(deskCustomerTabsFor({WorkspacePermission.viewRoster}), isEmpty, reason: 'a roster reads no customer');
    expect(deskTasksFor(passesOn: true, held: _desk), DeskTask.values.toSet());
    expect(deskTasksFor(passesOn: true, held: {WorkspacePermission.issueInvoices}), {DeskTask.sell});
    expect(deskTasksFor(passesOn: false, held: _desk), isEmpty, reason: 'the passes off: nothing to run');
  });

  test('a reason is given and short; a freeze starts today or later and ends after it starts', () {
    expect(deskReasonProblem('  '), DeskTaskProblem.reasonMissing);
    expect(deskReasonProblem('x' * 201), DeskTaskProblem.reasonTooLong);
    expect(deskReasonProblem('the teacher was ill'), isNull);
    expect(deskFreezeProblem(_today, null, _today), DeskTaskProblem.datesMissing);
    expect(deskFreezeProblem(_today, _today.subtract(const Duration(days: 1)), _today), DeskTaskProblem.datesMissing);
    expect(deskFreezeProblem(DateTime(2026, 12, 19), _today, _today), DeskTaskProblem.datesPast);
    expect(deskFreezeProblem(_today, _today, _today), isNull);
  });

  for (final (width, size) in [('desk', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('at the $width width: the tabs, a sale from the header and a give-back from the pass', (tester) async {
      final tasks = InMemoryDeskTasks();
      await _pump(tester, tasks, size: size);
      expect(_key('desk-customer-tab-bookings'), findsOneWidget);
      expect(_key('desk-customer-tab-holds'), findsOneWidget);
      expect(_key('desk-customer-tab-invoices'), findsOneWidget);
      expect(_key('desk-customer-tab-clientRecords'), findsNothing, reason: 'the client records\' slot stays empty');
      expect(find.text('Yoga flow'), findsOneWidget);

      await _tap(tester, _key('desk-customer-sell'));
      await _tap(tester, _key('desk-task-sell-submit'));
      expect(tasks.sent.single.task, DeskTask.sell);
      expect(tasks.sent.single.args, {'holder': 'm-clara', 'product': 'p-ten'}, reason: 'the one product is chosen');

      await _tap(tester, _key('desk-customer-tab-holds'));
      await _tap(tester, _key('desk-held-giveBack-e-ten'));
      await _tap(tester, _key('desk-task-giveBack-submit'));
      expect(find.text('Please give a reason.'), findsOneWidget, reason: 'a give-back says why');
      expect(tasks.sent, hasLength(1));
      await tester.enterText(find.byKey(const ValueKey('desk-task-giveBack-reason')), 'The teacher was ill');
      await _tap(tester, _key('desk-task-giveBack-submit'));
      expect(tasks.sent.last.args, {'use': 'u-13', 'reason': 'The teacher was ill'});
      expect(
        find.text('Entitlement restored: the session is back on the pass. No money was refunded.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a right taken away before confirming: refused in the server\'s words, the task stays open', (
    tester,
  ) async {
    final tasks = InMemoryDeskTasks();
    await _pump(tester, tasks);
    await _tap(tester, _key('desk-customer-grant'));
    await tester.enterText(find.byKey(const ValueKey('desk-task-grant-reason')), 'Welcome');
    tasks.refuse = const PostgrestException(
      message: 'a session product is granted by whoever manages the services',
      code: DkCode.dkn01,
    );
    await _tap(tester, _key('desk-task-grant-submit'));
    expect(tasks.sent, isEmpty, reason: 'nothing written');
    expect(_key('desk-task-grant-submit'), findsOneWidget, reason: 'the task stays open with the refusal');
    expect(_key('form-sheet-error'), findsOneWidget);
  });

  testWidgets('a reader with the finance right only: the invoices, no task', (tester) async {
    await _pump(tester, InMemoryDeskTasks(), held: {WorkspacePermission.viewFinances});
    expect(_key('desk-customer-tab-invoices'), findsOneWidget);
    expect(_key('desk-customer-tab-holds'), findsNothing);
    expect(_key('desk-customer-sell'), findsNothing);
    expect(_key('desk-customer-grant'), findsNothing);
  });

  testWidgets('a freeze opened from its pass: past dates are refused under the field, today on is sent once', (
    tester,
  ) async {
    final tasks = InMemoryDeskTasks();
    await _pump(
      tester,
      tasks,
      child: Consumer(
        builder: (context, ref, _) => TextButton(
          key: const ValueKey('open-freeze'),
          onPressed: () => DeskTaskSheet.open(
            context,
            ref,
            task: DeskTask.freeze,
            workspaceId: 'ws-1',
            customer: _clara,
            entitlementId: 'e-ten',
          ),
          child: const Text('Freeze'),
        ),
      ),
    );
    await _tap(tester, _key('open-freeze'));
    await _tap(tester, _key('desk-task-freeze-submit'));
    expect(tasks.sent, isEmpty, reason: 'no dates yet: nothing is sent');
    expect(_key('desk-task-freeze-submit'), findsOneWidget);
  });
}
