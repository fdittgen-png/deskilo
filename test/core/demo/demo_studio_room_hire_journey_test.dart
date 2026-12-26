// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton hires its rooms out in the Demo: Emil had the Treatment room for three hours at 18.00, 54.00, and a week
// later Studio A for two at 30.00, 60.00, both on the invoice of that month's end. Ada reads them in the studio; Emil finds
// price and invoice on his own page and reads a price before he reserves again. His own business sells ten places at 25.00
// and enters the studio's rent as one purchase by hand; neither side reads the other's customers, prices or payments. On a
// phone (390) and at the desk (1440), and twice from a reset with the same totals.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/money/providers/money_providers.dart' show invoiceQueriesProvider;
import 'package:deskilo/features/sessions/domain/session_room_hire.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/demo_studio.dart';

const RoomCaller _emil = (manages: false, reserves: true, practitionerId: 'demo-studio-emil');

DateTime _wall(DateTime at) => tz.TZDateTime.from(at, workspaceLocationOf(demoStudioZone));

/// The studio's rooms as Emil asks for them, over a business just reset.
InMemorySessionRoomHire _emilsRooms() => demoRoomHire(
  caller: (_) => _emil,
  now: () => demoSeedNow,
  wall: _wall,
  hiredOut: (
    terms: (_) => demoHireRules('GBP', demoStudioZone),
    lines: (_) async => demoStudioRates,
    finance: (_) => false,
    kept: demoStudioHire(demoSeedNow),
    issue: null,
    bills: (_) => false,
  ),
);

/// The room Emil had last month whose reservation is [id].
KeptRoomReservation _hired(String id) =>
    demoStudioHiredRooms(demoSeedNow).singleWhere((k) => k.details.reservationId == id);

/// The Demo as it starts, with both sides of the hire opened, looked at as [persona].
DemoFixture _bothSides(DemoPersona persona) => DemoFixture.build()
  ..revealStudio()
  ..revealPilates()
  ..becomePersona(persona);

/// What [invoices] come to.
int _total(Iterable<Invoice> invoices) => invoices.fold(0, (sum, i) => sum + i.totalCents);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// [words] inside the price of the reservation that is open.
Finder _price(String words) => find.descendant(of: _key('room-hold-price'), matching: find.textContaining(words));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 1000)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('Ada reads the rooms Emil hired, their price and the invoice they are on', (tester) async {
        _size(tester, size);
        final outer = await enterDemoStudio(tester);
        final ada = await pumpDemoStudio(tester, outer);
        final hired = demoStudioHiredRooms(ada.read(clockProvider).now()).last.details;
        final day = _wall(hired.startsAt).toIso8601String().substring(0, 10);
        ada.read(routerProvider).go('${Routes.sessionRoster}?day=$day');
        await tester.pumpAndSettle();
        // Ada teaches, so the page opens on her own; the studio's rooms are among all of them
        await _tap(tester, _key('roster-scope-all'));
        await _tap(tester, find.text('Studio A · Emil Brandt'));
        expect(_price('Price: £60.00'), findsOneWidget);
        expect(_price('2 × £30.00 (hour)'), findsOneWidget);
        expect(_price('On invoice SB-2026-0001'), findsOneWidget);
        expect(find.text('Reserved by the business: Ada'), findsOneWidget);

        final books = await ada.read(invoiceQueriesProvider).fetchInvoices(demoStudioSpaceId);
        final rent = books.singleWhere((i) => i.memberId == demoStudioEmilMemberId);
        expect([for (final l in rent.lines) l.amountCents], [5400, 6000]);
        expect(books.expand((i) => i.lines).where((l) => l.label.contains('Morning class')), isEmpty,
            reason: 'what Emil\'s clients pay him is nowhere in the studio\'s books');
        expect(tester.takeException(), isNull);
      });

      testWidgets('Emil finds price and invoice on his page, and reads a price before he reserves again', (tester) async {
        _size(tester, size);
        final studio = FakeWorkspaceRepository(workspaces: [demoStudioSpace()]);
        seedStudioPeople(studio, kTestNow);
        studio
          ..serverDefaultWorkspaceId = demoStudioSpaceId
          ..myMember = studio.otherMembers.singleWhere((m) => m.id == demoStudioEmilMemberId);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            ...standardTestOverrides(workspace: studio, sessionRoomReservations: _emilsRooms()),
            enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
            myPermissionsProvider.overrideWithValue({WorkspacePermission.reserveRooms}),
          ],
          child: const DeskiloApp(),
        ));
        await tester.pumpAndSettle();
        final treatment = _hired('demo-room-hired-treatment').details;
        unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first))
            .push(Routes.sessionMyRoomsOn(treatment.reservationId, treatment.startsAt)));
        await tester.pumpAndSettle();
        expect(_price('Price: £54.00'), findsOneWidget);
        expect(_price('3 × £18.00 (hour)'), findsOneWidget);
        expect(_price('On invoice SB-2026-0001'), findsOneWidget);

        Navigator.of(tester.element(_key('room-hold-sheet'))).pop();
        await tester.pumpAndSettle();
        await _tap(tester, _key('my-rooms-today'));
        await _tap(tester, _key('my-rooms-week-after'));
        await _tap(tester, _key('room-reserve-open'));
        await _tap(tester, _key('room-reserve-purpose-own_work'));
        await _tap(tester, _key('room-reserve-room-$demoTreatmentRoomId'));
        expect(find.descendant(of: _key('room-hire-price'), matching: find.text('Price: £18.00')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  test('twice from a reset: 54.00 and 60.00 of rent, 250.00 of sales, one purchase of 60.00, and nothing of the other side',
      () async {
    for (var run = 1; run <= 2; run++) {
      final rooms = _emilsRooms();
      final prices = rooms.store.prices;
      expect(prices['demo-room-hired-treatment']!.single.amountMinor, 5400, reason: 'run $run');
      expect(prices['demo-room-hired-studio']!.single.amountMinor, 6000, reason: 'run $run');

      // three hours of the Treatment room asked anew cost what the kept ones did
      final from = demoSeedNow.add(const Duration(days: 20));
      final quote = await rooms.quote((
        workspaceId: demoStudioSpaceId,
        roomId: demoTreatmentRoomId,
        from: from,
        to: from.add(const Duration(hours: 3)),
        practitionerId: null,
        reservationId: null,
      ));
      expect(quote, isA<RoomHirePriced>().having((q) => q.terms.amountMinor, 'amount', 5400));

      final fixture = _bothSides(DemoPersona.member);
      final studio = fixture.space(DemoSpaceKey.studio).money;
      expect(_total(studio.invoices.where((i) => i.memberId == demoStudioEmilMemberId)), 11400);

      final own = fixture.space(DemoSpaceKey.pilates).money;
      expect(own.invoices, hasLength(10));
      expect(own.invoices.map((i) => i.totalCents), everyElement(2500));
      expect(_total(own.invoices), 25000);
      final bills = await fixture.stores.at(DemoSpaceKey.pilates).buying.purchases.fetchPurchases(demoPilatesSpaceId);
      expect(bills.map((b) => (b.grossCents, b.currency)), [(6000, 'GBP')]);

      // Emil reads nothing of anybody else's room, and no customer or client of one side is known to the other
      final day = demoStudioMovedSaturday(demoSeedNow);
      final seen = await rooms.holds(demoStudioSpaceId, from: day, to: day.add(const Duration(days: 1)));
      expect([for (final h in seen) if (!h.mine) h.details], everyElement(isNull));
      await expectLater(rooms.record(demoStudioSpaceId, 'demo-room-reservation-dalia'), throwsA(isA<PostgrestException>()));
      expect(
        {for (final i in studio.invoices) i.memberId}.intersection({for (final i in own.invoices) i.memberId}),
        isEmpty,
      );
    }
  });

  test('neither side reads anything of the other, whoever looks', () async {
    final fixture = _bothSides(DemoPersona.member);
    List<String> listed() => [for (final w in fixture.workspaces.workspaces) w.id];
    expect(listed(), contains(demoPilatesSpaceId));
    expect(listed(), isNot(contains(demoStudioSpaceId)), reason: 'who keeps Emil\'s books is nobody in the studio');

    final studio = fixture.space(DemoSpaceKey.studio);
    final own = fixture.space(DemoSpaceKey.pilates);
    expect({for (final i in own.money.invoices) i.workspaceId}, {demoPilatesSpaceId});
    expect({for (final i in studio.money.invoices) i.workspaceId}, isNot(contains(demoPilatesSpaceId)));
    expect(own.money.ledger.where((e) => !e.memberId.startsWith('pilates-')), isEmpty);
    expect(studio.money.ledger.where((e) => e.memberId.startsWith('pilates-')), isEmpty);
    expect(own.money.services, isEmpty, reason: 'no catalogue of another business');
    final studioBills = await fixture.stores.at(DemoSpaceKey.studio).buying.purchases.fetchPurchases(demoStudioSpaceId);
    expect(studioBills.where((b) => b.id.startsWith('pilates-')), isEmpty);
    final ownPeople = {own.workspaces.myMember.id, for (final m in own.workspaces.otherMembers) m.id};
    final studioPeople = {studio.workspaces.myMember.id, for (final m in studio.workspaces.otherMembers) m.id};
    expect(ownPeople.intersection(studioPeople), isEmpty);

    fixture.becomePersona(DemoPersona.owner);
    expect(listed(), contains(demoStudioSpaceId));
    expect(listed(), isNot(contains(demoPilatesSpaceId)), reason: 'the studio\'s owner is nobody in Emil\'s business');
  });

  testWidgets('with the invoices to customers switched off in the Demo, Ada switches them on at the button', (tester) async {
    _size(tester, const Size(390, 844));
    final outer = await enterDemoStudio(tester);
    final ada = await pumpDemoStudio(tester, outer);
    final hired = demoStudioHiredRooms(ada.read(clockProvider).now()).last.details;
    (ada.read(sessionRoomReservationPortProvider) as InMemorySessionRoomHire).store.charges.remove(hired.reservationId);
    await ada.read(workspaceRepositoryProvider).setFeatureFlags(demoStudioSpaceId, {'standaloneInvoicing': false});
    ada.invalidate(myWorkspacesProvider);
    final day = _wall(hired.startsAt).toIso8601String().substring(0, 10);
    ada.read(routerProvider).go('${Routes.sessionRoster}?day=$day');
    await tester.pumpAndSettle();
    await _tap(tester, _key('roster-scope-all'));
    await _tap(tester, find.text('Studio A · Emil Brandt'));
    expect(find.text('Needs Standalone invoices, which is switched off.'), findsOneWidget);
    await _tap(tester, _key('feature-needed-switch-on-standaloneInvoicing'));
    await _tap(tester, _key('room-hold-invoice-now'));
    expect(_key('room-hold-invoice-now'), findsNothing);
    expect(_key('room-hold-invoice-open'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ada invoices an open hire now: a real invoice of the Demo stands in the studio\'s books', (tester) async {
    _size(tester, const Size(390, 844));
    final outer = await enterDemoStudio(tester);
    final ada = await pumpDemoStudio(tester, outer);
    // the Demo starts with both hires invoiced: here Studio A's is open again
    final hired = demoStudioHiredRooms(ada.read(clockProvider).now()).last.details;
    final rooms = ada.read(sessionRoomReservationPortProvider) as InMemorySessionRoomHire;
    rooms.store.charges.remove(hired.reservationId);
    Future<List<Invoice>> books() => ada.read(invoiceQueriesProvider).fetchInvoices(demoStudioSpaceId);
    final before = {for (final i in await books()) i.id};

    final day = _wall(hired.startsAt).toIso8601String().substring(0, 10);
    ada.read(routerProvider).go('${Routes.sessionRoster}?day=$day');
    await tester.pumpAndSettle();
    await _tap(tester, _key('roster-scope-all'));
    await _tap(tester, find.text('Studio A · Emil Brandt'));
    await _tap(tester, _key('room-hold-invoice-now'));

    final made = (await books()).where((i) => !before.contains(i.id)).single;
    expect((made.memberId, made.totalCents, made.currency), (demoStudioEmilMemberId, 6000, 'GBP'));
    expect(made.number, isNotEmpty);
    expect(_price('On invoice ${made.number}'), findsOneWidget);
    expect(_key('room-hold-invoice-now'), findsNothing);
    await _tap(tester, _key('room-hold-invoice-open'));
    expect(ada.read(routerProvider).routerDelegate.currentConfiguration.last.matchedLocation, Routes.invoice(made.id));
    expect(tester.takeException(), isNull);
  });
}
