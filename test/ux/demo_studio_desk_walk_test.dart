// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk of the Demo's studio: its owner sells a pass to a customer without an account, takes the payment and the pass
// counts, freezes it, and gives a session back, on a phone and at the desk. Each act answers and refuses as the server
// does, over one store of what people hold that is kept while the visitor changes whom they look through. A teacher sees
// their own people in the same table, without a figure and without the four acts; no persona of the Demo is a teacher of
// the studio, so that view is opened with a teacher's rights.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart' show DemoDeskStore;
import 'package:deskilo/core/demo/demo_clock.dart' show demoDateOf;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show demoStudioEmilMemberId, demoStudioUseId;
import 'package:deskilo/core/demo/seed/demo_studio_history_seed.dart';
import 'package:deskilo/features/money/domain/invoice_payment.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/providers/invoice_book_providers.dart';
import 'package:deskilo/features/sessions/domain/roster_outbox.dart';
import 'package:deskilo/features/sessions/domain/session_desk_tasks.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show MatchResolution;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../helpers/in_memory_roster_outbox_store.dart';
import '../helpers/screens/demo_studio.dart';

const _jade = 'demo-roster-member-jade', _camille = 'demo-roster-member-camille', _nina = 'demo-roster-member-nina';
const _hugo = 'demo-roster-member-hugo', _louis = 'demo-roster-member-louis';
const _leonard = 'brighton-customer-ferris';
const _camillesPass = 'demo-held-ten-camille';

/// What a teacher of a studio may do: read their rosters, check their people in, book their own appointments.
const _teacher = {
  WorkspacePermission.viewRoster,
  WorkspacePermission.checkInSessions,
  WorkspacePermission.bookOwnAppointments,
};

/// The places of the Demo's classes, whose changes are lost while the teacher is [offline].
class _LostChanges implements RosterCourses {
  _LostChanges(this._kept);

  final RosterCourses _kept;
  bool offline = false;

  @override
  void keep(SessionRoster roster) =>
      offline ? throw Exception('ClientException: connection closed') : _kept.keep(roster);

  @override
  Iterable<SessionRoster> get rosters => _kept.rosters;

  @override
  SessionRoster? rosterOf(String sessionId) => _kept.rosterOf(sessionId);

  @override
  Iterable<({SessionRoster session, PlacePayment payment})> get open => _kept.open;

  @override
  bool holds(String bookingId) => _kept.holds(bookingId);

  @override
  void dropped(String bookingId) => _kept.dropped(bookingId);

  @override
  Future<PlacePaidBy> settle(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required SettleHow how,
  }) => _kept.settle(workspaceId, requestId: requestId, bookingId: bookingId, how: how);
}

/// Every feature but filming, which would hide the names.
final _features = WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy);

Finder _key(String k) => find.byKey(ValueKey(k));

/// Shows what [finder] finds first and taps it.
Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

/// Shows [key] and taps it.
Future<void> _tap(WidgetTester tester, String key) => _press(tester, _key(key));

/// Opens the customer [name] in the table, a card on a phone and a row at the desk.
Future<void> _open(WidgetTester tester, String name) async {
  await showDemoCustomer(tester, name);
  await _press(tester, find.text(name));
}

/// Goes to [location] once the notice of the act before has gone.
Future<void> _go(WidgetTester tester, ProviderContainer demo, String location) async {
  await tester.pump(const Duration(seconds: 12));
  await tester.pumpAndSettle();
  demo.read(routerProvider).go(location);
  await tester.pumpAndSettle();
}

/// The window at [size], one pixel a point.
void _window(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Refused by the server's rule [reason].
Matcher _refusedFor(String reason) => throwsA(
  isA<PostgrestException>().having((e) => '${e.details}', 'details', contains(reason)),
);

/// The reference business of the Demo, asked through its ports by whoever holds [rights] (null: its owner).
class _Desk {
  _Desk({Set<WorkspacePermission>? rights}) {
    container = ProviderContainer(
      overrides: [
        ...demoOverrides(fixture),
        enabledFeaturesSyncProvider.overrideWith((ref) => _features),
        if (rights != null) myPermissionsProvider.overrideWithValue(rights),
      ],
    );
    addTearDown(container.dispose);
  }

  /// The desk once its business and the person's rights are read, as they are before any page of it opens.
  /// [teacher] opens Studio Brighton as that member of it, and [studio] as the visitor.
  static Future<_Desk> open({Set<WorkspacePermission>? rights, bool studio = false, String? teacher}) async {
    final desk = _Desk(rights: rights);
    if (studio || teacher != null) {
      desk.fixture.revealStudio();
      final people = desk.fixture.space(DemoSpaceKey.studio).workspaces;
      if (teacher != null) {
        people.myMember = people.otherMembers.singleWhere((m) => m.id == teacher);
        desk.fixture.workspaces.extraMyMemberships
          ..removeWhere((m) => m.workspaceId == demoStudioSpaceId)
          ..add(people.myMember);
      }
    }
    desk.container
      ..listen(myPermissionsProvider, (_, _) {})
      ..listen(myMemberProvider, (_, _) {});
    await pumpEventQueue();
    if (studio || teacher != null) {
      await desk.container.read(activeWorkspaceIdProvider.notifier).select(demoStudioSpaceId);
      await pumpEventQueue();
    }
    return desk;
  }

  final DemoFixture fixture = DemoFixture.build();
  late final ProviderContainer container;

  static const ws = demoFirstSpaceId;
  DemoMoney get money => fixture.money;
  DeskTasksPort get tasks => container.read(deskTasksPortProvider);

  /// The desk's table.
  Future<DeskCustomers> table() => container.read(deskCustomersPortProvider).read(ws);

  /// What the table says [memberId] holds.
  Future<List<DeskHolding>> shown(String memberId) async =>
      (await table()).customers.singleWhere((c) => c.memberId == memberId).holdings!;

  /// What [memberId] holds, as their pane and their own page read it.
  Future<List<HeldEntitlement>> held(String memberId) async =>
      (await container.read(sessionHoldingsPortProvider).holdingsOf(ws, memberId)).entitlements;

  /// Sells Jade the ten-class pass and answers its invoice's id.
  Future<String> sellJade() async {
    final before = {for (final i in money.invoices) i.id};
    await tasks.sell(ws, requestId: 'sale', holderId: _jade, productId: 'demo-product-ten');
    return money.invoices.singleWhere((i) => !before.contains(i.id)).id;
  }

  /// Takes [cents] on [invoiceId] at the desk.
  Future<void> pay(String invoiceId, int cents, String request) => money.invoiceCommands.takeInvoicePayment(
    InvoicePaymentRequest(
      requestId: request,
      workspaceId: ws,
      invoiceId: invoiceId,
      amountCents: cents,
      method: PaymentMethod.cash,
    ),
  );
}

void main() {
  test('a pass sold waits for its invoice: a part leaves it pending, the whole makes it active', () async {
    final desk = await _Desk.open();
    final invoice = await desk.sellJade();
    final total = desk.money.invoices.singleWhere((i) => i.id == invoice).totalCents;
    expect((await desk.shown(_jade)).single.pending, isTrue);
    await desk.pay(invoice, total ~/ 2, 'part');
    expect((await desk.shown(_jade)).single.pending, isTrue, reason: 'a part paid buys nothing');
    await desk.pay(invoice, total - total ~/ 2, 'rest');
    expect((await desk.shown(_jade)).single.pending, isFalse);
    expect((await desk.held(_jade)).single.state, HeldState.active);
  });

  test('a payment booked first and matched to the invoice makes the pass active too', () async {
    final desk = await _Desk.open();
    final invoice = await desk.sellJade();
    final total = desk.money.invoices.singleWhere((i) => i.id == invoice).totalCents;
    final payment = desk.money.seedPayment(_jade, total);
    await desk.money.invoiceCommands.matchInvoice(
      invoiceId: invoice,
      paymentLedgerId: payment,
      resolution: MatchResolution.exact,
    );
    expect((await desk.held(_jade)).single.state, HeldState.active);
  });

  test('a freeze moves the end by its days, once per request, and is refused as the server refuses it', () async {
    final desk = await _Desk.open();
    final before = (await desk.held(_camille)).single;
    final today = before.validUntil!.subtract(const Duration(days: 157));
    DateTime day(int n) => DateTime(today.year, today.month, today.day + n);
    Future<void> freeze(String request, int from, int to, {String pass = _camillesPass}) =>
        desk.tasks.freeze(_Desk.ws, requestId: request, entitlementId: pass, from: day(from), to: day(to));
    await freeze('f1', 3, 9);
    await freeze('f1', 3, 9);
    final after = (await desk.held(_camille)).single;
    expect(after.validUntil, DateTime(before.validUntil!.year, before.validUntil!.month, before.validUntil!.day + 7));
    expect(after.freezes, hasLength(1));
    await expectLater(freeze('f2', 9, 12), _refusedFor('overlap'));
    await expectLater(freeze('f3', -1, 2), _refusedFor('in_the_past'));
    await expectLater(freeze('f4', 5, 4), _refusedFor('dates'));
    await expectLater(freeze('f5', 400, 401), _refusedFor('expired'));
    await expectLater(freeze('f6', 1, 2, pass: 'nobody'), _refusedFor('not_active'));
    await desk.sellJade();
    final waiting = (await desk.held(_jade)).single.id;
    await expectLater(freeze('f7', 1, 2, pass: waiting), _refusedFor('not_active'));
    await freeze('f8', 0, 1);
    expect((await desk.shown(_camille)).single.frozenUntil, day(1), reason: 'the table names a freeze of today');
  });

  test('a use is given back once, by its id; a membership counts no sessions left', () async {
    final desk = await _Desk.open();
    final pass = (await desk.held(_camille)).single;
    expect((pass.sessionsLeft, pass.uses.length), (9, 1), reason: 'what the roster says her pass paid is its use');
    Future<DeskGiveBackDone> back(String request, String use, {String reason = 'The teacher was ill'}) =>
        desk.tasks.giveBack(_Desk.ws, requestId: request, useId: use, reason: reason);
    final use = pass.uses.single.id;
    await expectLater(back('g0', use, reason: ' '), _refusedFor('give_back_shape'));
    expect(await back('g1', use), (sessionsLeft: 10, replayed: false));
    expect(await back('g1', use), (sessionsLeft: 10, replayed: true));
    await expectLater(back('g1', use, reason: 'Another'), throwsA(isA<PostgrestException>()));
    await expectLater(back('g2', use), _refusedFor('given_back'));
    await expectLater(back('g3', 'nobody'), _refusedFor('use_unknown'));
    expect((await desk.held(_camille)).single.sessionsLeft, 10);
    expect((await desk.shown(_camille)).single.sessionsLeft, 10);
    final hugo = (await desk.held(_hugo)).single;
    expect(await back('g4', hugo.uses.single.id), (sessionsLeft: null, replayed: false));
    expect((await desk.held(_hugo)).single.usedOn, isEmpty);
    final trial = (await desk.held(_louis)).firstWhere((e) => e.kind == SessionProductKind.trial);
    await expectLater(back('g5', trial.uses.single.id), _refusedFor('upcoming'));
  });

  test('a grant is active at once, writes no invoice and says why', () async {
    final desk = await _Desk.open();
    final invoices = desk.money.invoices.length;
    Future<void> grant(String reason) => desk.tasks.grant(
      _Desk.ws,
      requestId: 'grant',
      holderId: _nina,
      productId: 'demo-product-ten',
      reason: reason,
    );
    await expectLater(grant(''), _refusedFor('grant_reason'));
    await grant('A gift');
    await grant('A gift');
    expect((await desk.held(_nina)).map((e) => e.state), [HeldState.active, HeldState.active]);
    expect(desk.money.invoices, hasLength(invoices));
  });

  test('the store is one, and stays while the visitor changes whom they look through', () async {
    final desk = await _Desk.open();
    await desk.sellJade();
    desk.container.invalidate(deskTasksPortProvider);
    expect(await desk.shown(_jade), hasLength(1));
    final table = {for (final c in (await desk.table()).customers) c.memberId: c.holdings!};
    // the table leaves out what has ended, which the pane keeps
    final today = demoDateOf(desk.money.clock());
    for (final id in table.keys) {
      expect(
        table[id]!.map((h) => (h.entitlementId, h.sessionsLeft)).toSet(),
        {for (final e in await desk.held(id)) if (e.state != HeldState.revoked && !e.endedOn(today)) (e.id, e.sessionsLeft)},
        reason: 'the table and the pane of $id read the same',
      );
    }
  });

  test('Emil finds in Studio Brighton whoever has an appointment with him, and not the people of Dalia alone', () async {
    /// Who the customers' table of the studio names to [memberId], with [rights].
    Future<DeskCustomers> tableOf(String? memberId, {Set<WorkspacePermission>? rights}) async {
      final desk = await _Desk.open(rights: rights, studio: true, teacher: memberId);
      expect((await desk.container.read(myMemberProvider.future))?.id, memberId ?? desk.fixture.activeMemberId);
      return desk.container.read(deskCustomersPortProvider).read(demoStudioSpaceId);
    }

    final emil = await tableOf(demoStudioEmilMemberId, rights: _teacher);
    final desk = await tableOf(null, rights: {..._teacher, WorkspacePermission.manageReservations});
    expect(emil.scope, DeskCustomerScope.own);
    final names = emil.customers.map((c) => c.name).toSet();
    expect(names, contains('Ellie Hughes'), reason: 'her massage is his');
    expect(emil.customers.every((c) => c.holdings == null && c.noShows == null && c.lateCancellations == null), isTrue);
    expect(desk.scope, DeskCustomerScope.all);
    expect(desk.customers.map((c) => c.name).toSet().difference(names), isNotEmpty, reason: 'the desk reads more people than he does');
  });

  test('a teacher reads their own people without a figure, and none of the four acts', () async {
    final owner = await (await _Desk.open()).table();
    final desk = await _Desk.open(rights: _teacher);
    final own = await desk.table();
    expect(own.scope, DeskCustomerScope.own);
    expect(own.customers.map((c) => c.memberId), containsAll([_camille, _hugo, _jade, _louis, _nina]));
    expect(own.customers.map((c) => c.name), isNot(contains('Max Bertin')), reason: 'another teacher had him');
    expect(owner.customers.map((c) => c.name), contains('Max Bertin'));
    for (final c in own.customers) {
      expect((c.holdings, c.lateCancellations, c.noShows), (null, null, null));
    }
    await expectLater(
      desk.tasks.grant(_Desk.ws, requestId: 'r', holderId: _jade, productId: 'demo-product-ten', reason: 'x'),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn01)),
    );
    await expectLater((await _Desk.open(rights: const {})).table(), throwsA(isA<PostgrestException>()));
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    final at = 'at ${size.width.toInt()}';
    testWidgets('$at: the owner sells, takes the payment, freezes and gives back', (tester) async {
      _window(tester, size);
      final outer = await enterDemoStudio(tester);
      final demo = await pumpDemoStudio(tester, outer, location: '/sessions/customers');
      expect(demo.read(currentWorkspaceProvider).value?.id, demoStudioSpaceId);

      await _open(tester, 'Leonard Ferris');
      await _tap(tester, 'desk-customer-sell');
      await _tap(tester, 'desk-task-sell-choice');
      await _tap(tester, 'desk-task-choice-demo-studio-product-ten');
      await _tap(tester, 'desk-task-sell-submit');
      Future<HeldEntitlement> pass() async =>
          (await demo.read(sessionHoldingsPortProvider).holdingsOf(demoStudioSpaceId, _leonard)).entitlements.single;
      expect((await pass()).state, HeldState.pending);
      final id = (await pass()).id;
      await _tap(tester, 'desk-customer-tab-holds');
      expect(find.textContaining('payment'), findsWidgets, reason: 'the pass says it waits for its payment');

      // the invoice of the sale is the newest one of the studio
      final invoices = await demo.read(invoicesProvider.future);
      final invoice = invoices.firstWhere((i) => i.memberId == _leonard);
      await _go(tester, demo, '/invoices/${invoice.id}');
      expect(_key('demo-bar-date'), findsOneWidget, reason: 'the page of the payment says that this is the Demo');
      await _tap(tester, 'invoice-page-receive');
      await _tap(tester, 'invoice-payment-save');
      expect((await pass()).state, HeldState.active);

      await _go(tester, demo, '/sessions/customers');
      await _open(tester, 'Leonard Ferris');
      await _tap(tester, 'desk-customer-tab-holds');
      final end = (await pass()).validUntil!;
      await _tap(tester, 'desk-held-freeze-$id');
      for (final field in ['from', 'to']) {
        // the calendar of the field opens on today
        await _press(tester, find.descendant(of: _key('desk-task-freeze-$field'), matching: find.byType(IconButton)));
        await _press(tester, find.text('OK'));
      }
      await _tap(tester, 'desk-task-freeze-submit');
      expect((await pass()).validUntil, DateTime(end.year, end.month, end.day + 1));

      await _go(tester, demo, '/invoices');
      await _go(tester, demo, '/sessions/customers');
      // a customer of the years behind the studio whose pass paid for a class they came to
      final years = demoStudioHistory((demo.read(deskTasksPortProvider) as DemoDeskStore).today());
      final past = years.bookings.lastWhere((b) => b.used > 0 && b.paidBy!.kind == DemoStudioSaleKind.pass &&
          !b.paidBy!.validUntil.isBefore(years.today) && years.leftToBook(b.paidBy!)! < 9);
      final held = 'demo-held-${past.paidBy!.id}';
      Future<int> left() async => (await demo.read(sessionHoldingsPortProvider)
          .holdingsOf(demoStudioSpaceId, past.customerId)).entitlements.singleWhere((e) => e.id == held).sessionsLeft!;
      final before = await left();
      await _open(tester, years.customers.singleWhere((c) => c.id == past.customerId).name);
      await _tap(tester, 'desk-customer-tab-holds');
      await _tap(tester, 'desk-held-giveBack-$held');
      if (_key('desk-task-giveBack-choice').evaluate().isNotEmpty) {
        await _tap(tester, 'desk-task-giveBack-choice');
        await _tap(tester, 'desk-task-choice-${demoStudioUseId(past.held.id, past.customerId)}');
      }
      await tester.enterText(_key('desk-task-giveBack-reason'), 'The teacher was ill');
      await _tap(tester, 'desk-task-giveBack-submit');
      expect(find.textContaining('No money was refunded'), findsOneWidget);
      expect(await left(), before + 1);
      final row = find.descendant(of: _key('desk-customer-held-$held'), matching: find.textContaining('${before + 1} session'));
      expect(row, findsWidgets, reason: 'the pass on the pane counts the session given back');
      expect(tester.takeException(), isNull);
    });

    testWidgets('$at: a teacher opens the same table without an amount and without the acts', (tester) async {
      _window(tester, size);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...demoOverrides(DemoFixture.build()),
            enabledFeaturesSyncProvider.overrideWith((ref) => _features),
            myPermissionsProvider.overrideWithValue(_teacher),
          ],
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      await _go(tester, ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))), '/sessions/customers');
      expect(find.text('Camille Roux'), findsOneWidget);
      expect(find.text('Max Bertin'), findsNothing);
      expect(_key('customers-sell'), findsNothing);
      await _open(tester, 'Camille Roux');
      for (final act in DeskTask.values) {
        expect(_key('desk-customer-${act.name}'), findsNothing);
        expect(_key('desk-held-${act.name}-$_camillesPass'), findsNothing);
      }
      expect(find.textContaining(RegExp('[€£]')), findsNothing, reason: 'no amount is a teacher\'s to read');
      expect(tester.takeException(), isNull);
    });

    testWidgets('$at: a teacher checks a class in, one of them offline, and it is sent when the connection is back', (tester) async {
      _window(tester, size);
      final kept = InMemoryRosterOutboxStore();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...demoOverrides(DemoFixture.build()),
            enabledFeaturesSyncProvider.overrideWith((ref) => _features),
            myPermissionsProvider.overrideWithValue(_teacher),
            rosterOutboxStoreProvider.overrideWithValue(kept),
            // the Demo keeps no queue of its own: the walk gives it the one the app keeps for a real business
            rosterOutboxOwnerProvider.overrideWithValue(
              (ws) => RosterOutboxOwner(installation: 'demo', account: 'teacher', workspaceId: ws),
            ),
          ],
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      final demo = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
      final roster = demo.read(sessionRosterPortProvider) as InMemorySessionRoster;
      final now = roster.now();
      final running = roster.sessions.firstWhere((s) => !s.startsAt.isAfter(now) && s.endsAt.isAfter(now));
      // the desk books one more person into it, so that two are to be checked in
      roster.courses!.keep(running.withPlaces([
        ...running.places,
        const RosterPlace(bookingId: 'walk-booking', memberId: 'demo-regular-alice', person: 'Alice Morin',
            state: RosterPlaceState.booked, payment: PlacePayment(currency: 'EUR')),
      ]));
      final booked = [for (final p in roster.sessions.singleWhere((s) => s.sessionId == running.sessionId).places) if (p.state == RosterPlaceState.booked) p.bookingId];
      RosterPlaceState stateOf(String id) =>
          roster.sessions.expand((s) => s.places).singleWhere((p) => p.bookingId == id).state;
      await _go(tester, demo, '/sessions/roster/${running.sessionId}');

      await _tap(tester, 'roster-checkin-${booked.first}');
      expect(stateOf(booked.first), RosterPlaceState.attended);

      // the notice of the check-in goes before the next tap
      await tester.pump(const Duration(seconds: 12));
      await tester.pumpAndSettle();
      // the port the page reads now: it was made again once the person's rights were read
      final port = demo.read(sessionRosterPortProvider) as InMemorySessionRoster;
      final line = _LostChanges(port.courses!)..offline = true;
      port.courses = line;
      await _tap(tester, 'roster-checkin-${booked[1]}');
      expect(_key('roster-not-sent-${booked[1]}'), findsOneWidget);
      expect(stateOf(booked[1]), RosterPlaceState.booked, reason: 'nothing arrived yet');
      expect(kept.value, contains(booked[1]));

      line.offline = false;
      await _tap(tester, 'roster-send-queued');
      expect(_key('roster-not-sent-${booked[1]}'), findsNothing);
      expect(stateOf(booked[1]), RosterPlaceState.attended);
      expect(tester.takeException(), isNull);
    });
  }
}
