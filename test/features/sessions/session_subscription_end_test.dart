// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A monthly subscription is read and ended: at the desk by whoever issues invoices, and by its holder on their own page. The
// question names the last day; a refusal and a lost answer are said in words with the question still open, an answer that
// was lost is asked for again under the same request, and a second press sends nothing twice. The Demo keeps the rules.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/parties/joined_records.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_desk_customers.dart';
import 'package:deskilo/features/sessions/domain/session_desk_customers.dart';
import 'package:deskilo/features/sessions/presentation/session_customer_pane.dart';
import 'package:deskilo/features/sessions/presentation/session_holdings_screen.dart';
import 'package:deskilo/features/sessions/presentation/session_subscription_end.dart';
import 'package:deskilo/features/sessions/providers/session_desk_customer_providers.dart';
import 'package:deskilo/features/sessions/providers/session_holding_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/in_memory_desk_tasks.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _today = DateTime(2027, 1, 20);

/// Clara's subscription since November, invoiced to [until] (`YYYY-MM`).
HeldSubscription _sub({String until = '2027-01', HeldSubscriptionState state = HeldSubscriptionState.active}) => HeldSubscription(
  id: 's-1',
  name: 'Every class',
  priceMinor: 6900,
  currency: 'EUR',
  startDate: DateTime(2026, 11, 5),
  state: state,
  stateFrom: state == HeldSubscriptionState.paused ? DateTime(2027, 1, 10) : null,
  revision: 3,
  billed: {'2026-11', '2026-12', '2027-01', until},
);

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).last);
  await tester.pumpAndSettle();
  await tester.tap(_key(key).last);
  await tester.pumpAndSettle();
}

/// The desk's server: each call waits for [gate] when set, and is done but never answered while [loses].
class _Desk extends InMemoryDeskTasks {
  Completer<void>? gate;
  bool loses = false;
  final requests = <String>[];

  @override
  Future<void> endSubscription(
    String workspaceId, {
    required String requestId,
    required String subscriptionId,
    required int revision,
    required DateTime from,
  }) async {
    requests.add(requestId);
    await gate?.future;
    if (!ended.any((e) => e['request'] == requestId)) {
      await super.endSubscription(workspaceId,
          requestId: requestId, subscriptionId: subscriptionId, revision: revision, from: from);
    }
    if (loses) throw const _Lost();
  }
}

/// An answer that did not arrive.
class _Lost implements Exception {
  const _Lost();

  @override
  String toString() => 'SocketException: connection reset';
}

/// The server for a holder's own end: loses the first answers as [losses] says, or refuses with [refuse].
class _Own implements OwnSubscriptionsPort {
  _Own({this.losses = 0, this.refuse});

  int losses;
  Exception? refuse;
  final requests = <String>[];

  @override
  Future<DateTime?> end(String workspaceId, {required String requestId, required String subscriptionId}) async {
    requests.add(requestId);
    if (refuse case final error?) throw error;
    if (losses-- > 0) throw const _Lost();
    return DateTime(2027, 1, 31);
  }
}

/// Opens what Clara holds at the desk, read by somebody with [held].
Future<void> _pane(WidgetTester tester, _Desk desk, HeldSubscription sub, {Set<WorkspacePermission>? held}) async {
  const clara = DeskCustomer(memberId: 'm-clara', name: 'Clara Petit');
  await pumpApp(
    tester,
    const DeskCustomerPane(workspaceId: 'ws-1', customer: clara),
    size: const Size(390, 844),
    overrides: [
      joinedRecordsProvider.overrideWith((ref) async => JoinedRecords.none),
      myPermissionsProvider.overrideWithValue(held ?? {WorkspacePermission.manageServices, WorkspacePermission.issueInvoices}),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      clockProvider.overrideWithValue(FixedClock(_today)),
      realClockProvider.overrideWithValue(FixedClock(_today)),
      businessDateOfProvider.overrideWithValue((at) => DateTime(at.year, at.month, at.day)),
      deskTasksPortProvider.overrideWithValue(desk),
      sessionHoldingsPortProvider.overrideWithValue(
        InMemorySessionHoldings((_, _) => SessionHoldings(subscriptions: [sub])),
      ),
      deskCustomersPortProvider.overrideWithValue(
        InMemoryDeskCustomers(const DeskCustomers(scope: DeskCustomerScope.all, customers: [clara])),
      ),
    ],
  );
  await tester.pumpAndSettle();
  await _tap(tester, 'desk-customer-tab-holds');
}

/// Opens the holder's own page with [sub], its end sent to [own]; with [ends] the next read has it ended once it was asked.
Future<void> _mine(WidgetTester tester, _Own own, HeldSubscription sub, {bool ends = false}) async {
  await pumpApp(
    tester,
    const SessionHoldingsScreen(),
    size: const Size(390, 844),
    overrides: [
      ...standardTestOverrides(clock: FixedClock(_today)),
      businessDateOfProvider.overrideWithValue((at) => DateTime(at.year, at.month, at.day)),
      ownSubscriptionsPortProvider.overrideWithValue(own),
      sessionHoldingsPortProvider.overrideWithValue(
        InMemorySessionHoldings((_, _) => SessionHoldings(
          subscriptions: [if (ends && own.requests.isNotEmpty) sub.endedAfter(DateTime(2027, 1, 31)) else sub],
        )),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  test('the last day: of the last month invoiced at the desk, of the month that runs for the holder', () {
    expect(_sub().lastDayIfEndedOn(_today), DateTime(2027, 1, 31));
    expect(_sub(until: '2027-02').lastDayIfEndedOn(_today), DateTime(2027, 2, 28));
    expect(_sub(until: '2027-02').lastDayIfLeftOn(_today), DateTime(2027, 1, 31));
    expect(_sub().lastDayIfEndedOn(DateTime(2027, 2, 2)), DateTime(2027, 2, 28), reason: 'the night has not invoiced it yet');
    final later = HeldSubscription(id: 's', name: 'S', priceMinor: 1, currency: 'EUR', startDate: DateTime(2027, 2),
        state: HeldSubscriptionState.active, billed: const {'2027-02'});
    expect((later.lastDayIfEndedOn(_today), later.lastDayIfLeftOn(_today)), (DateTime(2027, 2, 28), DateTime(2027, 2, 28)));
    final ended = _sub().endedAfter(DateTime(2027, 1, 31));
    expect((ended.lastDayIfEndedOn(_today), ended.lastDayIfLeftOn(_today), ended.revision), (null, null, 4));
    expect(ended.nextBilledMonth(_today), isNull);
    expect(_sub(state: HeldSubscriptionState.paused).lastDayIfEndedOn(_today), DateTime(2027, 1, 31));
  });

  testWidgets('the desk reads the months and ends it after the last one invoiced', (tester) async {
    final desk = _Desk();
    await _pane(tester, desk, _sub(until: '2027-02'));
    for (final line in ['€69.00 a month', 'Month running: January 2027', 'Invoiced until Feb 28, 2027', 'Next month billed: March 2027']) {
      expect(find.textContaining(line), findsOneWidget, reason: line);
    }
    await _tap(tester, 'desk-subscription-end-s-1');
    expect(find.textContaining('Its last day is Feb 28, 2027.'), findsOneWidget);
    expect(find.textContaining('is credited, unless a class is booked'), findsOneWidget);
    desk.gate = Completer();
    await tester.tap(_key('subscription-end-submit'));
    await tester.pump();
    await tester.tap(_key('subscription-end-submit'), warnIfMissed: false);
    await tester.pump();
    desk.gate!.complete();
    await tester.pumpAndSettle();
    expect(desk.requests, hasLength(1), reason: 'a second press sends nothing');
    expect(desk.ended.single, containsPair('from', DateTime(2027, 3)));
    expect(desk.ended.single, containsPair('revision', 3));
    expect(find.text('The subscription ends on Feb 28, 2027.'), findsOneWidget);
  });

  testWidgets('the desk: a refusal and a lost answer are said, and the same request is sent again', (tester) async {
    final desk = _Desk()..refuse = const PostgrestException(message: 'moved', code: DkCode.dko11, details: '{"reason": "revision"}');
    await _pane(tester, desk, _sub());
    await _tap(tester, 'desk-subscription-end-s-1');
    await _tap(tester, 'subscription-end-submit');
    expect(_key('form-sheet-error'), findsOneWidget);
    expect(desk.ended, isEmpty);
    desk
      ..refuse = null
      ..loses = true;
    await _tap(tester, 'subscription-end-submit');
    expect(find.textContaining('connection'), findsOneWidget);
    desk.loses = false;
    await _tap(tester, 'subscription-end-submit');
    expect(desk.requests[1], desk.requests[2]);
    expect(desk.ended, hasLength(1));
    expect(_key('subscription-end-submit'), findsNothing);
  });

  testWidgets('the desk offers no end without the right to issue invoices, nor for one that is ended', (tester) async {
    await _pane(tester, _Desk(), _sub(), held: {WorkspacePermission.manageServices});
    expect(_key('desk-subscription-s-1'), findsOneWidget);
    expect(_key('desk-subscription-end-s-1'), findsNothing);
  });

  testWidgets('an ended subscription says its last day and offers no end', (tester) async {
    await _pane(tester, _Desk(), _sub().endedAfter(DateTime(2027, 1, 31)));
    expect(find.textContaining('Ends on Jan 31, 2027'), findsOneWidget);
    expect(_key('desk-subscription-end-s-1'), findsNothing);
  });

  for (final state in [HeldSubscriptionState.active, HeldSubscriptionState.paused]) {
    testWidgets('its holder ends one that is ${state.name} with the month that runs, and a lost answer is asked again', (tester) async {
      final own = _Own(losses: 1);
      await _mine(tester, own, _sub(until: '2027-02', state: state));
      await _tap(tester, 'subscription-end-s-1');
      expect(find.textContaining('Its last day is Jan 31, 2027. You do not need to give a reason.'), findsOneWidget);
      await _tap(tester, 'subscription-end-submit');
      expect(find.textContaining('connection'), findsOneWidget);
      await _tap(tester, 'subscription-end-submit');
      expect(own.requests, hasLength(2));
      expect(own.requests.toSet(), hasLength(1));
      expect(find.text('The subscription ends on Jan 31, 2027.'), findsOneWidget);
    });
  }

  testWidgets('its holder reads why it was not ended', (tester) async {
    final own = _Own(refuse: const PostgrestException(message: 'not yours', code: DkCode.dkn01));
    await _mine(tester, own, _sub());
    await _tap(tester, 'subscription-end-s-1');
    await _tap(tester, 'subscription-end-submit');
    expect(find.textContaining('This subscription can no longer be ended'), findsOneWidget);
    expect(_key('subscription-end-submit'), findsOneWidget, reason: 'the question stays open');
  });

  testWidgets('the question says a refusal in the words of whoever asks it', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('ask'),
          onPressed: () => askEndSubscription(
            context,
            question: 'End it?',
            send: (_) async => const PostgrestException(message: 'not yours', code: DkCode.dkn01),
            refused: (_) => 'Not yours',
            done: () => 'Ended',
          ),
          child: const Text('Ask'),
        ),
      ),
    );
    await _tap(tester, 'ask');
    await _tap(tester, 'subscription-end-submit');
    expect(find.text('Not yours'), findsOneWidget);
    expect(find.text('Ended'), findsNothing);
  });

  testWidgets('what the holder has is read again once it is ended', (tester) async {
    final own = _Own();
    await _mine(tester, own, _sub(), ends: true);
    await _tap(tester, 'subscription-end-s-1');
    await _tap(tester, 'subscription-end-submit');
    expect(find.textContaining('Ends on Jan 31, 2027'), findsOneWidget);
    expect(_key('subscription-end-s-1'), findsNothing);
  });

  test('the Demo: a sale opens the subscription with its month, from today or the next first, and it is ended once', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(
      overrides: [
        ...demoOverrides(fixture),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
      ],
    );
    addTearDown(container.dispose);
    const ws = 'ws-1', camille = 'demo-roster-member-camille';
    final now = fixture.money.clock();
    final today = DateTime(now.year, now.month, now.day), next = DateTime(now.year, now.month + 1);
    final desk = container.read(deskTasksPortProvider);
    Future<void> sell(String request, {DateTime? start}) =>
        desk.sell(ws, requestId: request, holderId: camille, productId: 'demo-product-membership', start: start);
    Future<SessionHoldings> held() => container.read(sessionHoldingsPortProvider).holdingsOf(ws, camille);
    Matcher refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

    await expectLater(sell('r-0', start: DateTime(next.year, next.month, 2)), refused(DkCode.dko07));
    await sell('r-1');
    await sell('r-1');
    await sell('r-2', start: next);
    final subs = (await held()).subscriptions;
    expect([for (final s in subs) (s.startDate, s.billed.single)],
        [(today, billingMonth(today)), (next, billingMonth(next))]);
    final month = (await held()).entitlements.firstWhere((e) => e.id == 'demo-given-r-2');
    expect((month.state, month.validFrom, month.validUntil),
        (HeldState.pending, next, DateTime(next.year, next.month + 1, 0)));

    Future<void> end(String request, int revision) => desk.endSubscription(ws,
        requestId: request, subscriptionId: subs.first.id, revision: revision, from: next);
    await expectLater(end('e-0', 9), refused(DkCode.dko11));
    await end('e-1', subs.first.revision);
    await end('e-1', subs.first.revision);
    expect((await held()).subscriptions.first.endDate, DateTime(next.year, next.month, 0));
    await expectLater(end('e-2', subs.first.revision + 1), refused(DkCode.dko07));
  });

  test('the Demo: a person ends their own subscription once, and nobody else\'s', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(
      overrides: [
        ...demoOverrides(fixture),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      ],
    );
    addTearDown(container.dispose);
    container.listen(myMemberProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    final me = (await container.read(myMemberProvider.future))!;
    Future<HeldSubscription> mine() async =>
        (await container.read(sessionHoldingsPortProvider).holdingsOf('ws-1', me.id)).subscriptions.single;
    final own = container.read(ownSubscriptionsPortProvider);
    final now = fixture.money.clock();
    final last = DateTime(now.year, now.month + 1, 0);
    await mine();
    expect(await own.end('ws-1', requestId: 'e-1', subscriptionId: (await mine()).id), last);
    expect(await own.end('ws-1', requestId: 'e-1', subscriptionId: (await mine()).id), last);
    expect((await mine()).endDate, last);
    await expectLater(own.end('ws-1', requestId: 'e-2', subscriptionId: 'somebody-else'), 
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn01)));
  });
}
