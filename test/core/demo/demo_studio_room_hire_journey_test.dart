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
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/money/domain/purchase.dart';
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
  ),
);

/// The room Emil had last month whose reservation is [id].
KeptRoomReservation _hired(String id) =>
    demoStudioHiredRooms(demoSeedNow).singleWhere((k) => k.details.reservationId == id);

/// Emil's own business: a class of ten people at 25.00 each, and the studio's rent of 60.00 entered by hand.
({DemoMoney money, FakePurchaseRepository purchases}) _emilsBusiness() {
  final money = DemoMoney(clock: () => demoSeedNow)..invoices.clear();
  for (var i = 1; i <= 10; i++) {
    money.invoices.add(Invoice(
      id: 'emil-sale-$i',
      workspaceId: 'emils-business',
      memberId: 'emils-client-$i',
      number: 'EB-$i',
      issuedAt: demoSeedNow,
      title: 'Morning class',
      lines: const [InvoiceLine(label: 'Morning class', amountCents: 2500)],
      totalCents: 2500,
      currency: 'GBP',
      memberName: 'Client $i of Emil',
      memberAddress: '',
      workspaceName: 'Emil Brandt',
      workspaceAddress: '',
      issuerName: 'Emil Brandt',
      signature: 'b' * 64,
    ));
  }
  final purchases = FakePurchaseRepository(workspaceId: 'emils-business', functionalCurrency: 'GBP')
    ..addApprovedBill(
      const PurchaseDetail(
        summary: PurchaseSummary(
          id: 'emil-rent',
          kind: PurchaseKind.bill,
          state: PurchaseState.draft,
          category: 'Rent',
          reference: 'SB-2026-0001',
          currency: 'GBP',
          grossCents: 6000,
        ),
        revision: 1,
        lines: [PurchaseLine(lineNo: 1, description: 'Studio A, two hours', grossCents: 6000, recognitionKind: 'operating')],
        sources: [],
        supplierName: 'Studio Brighton',
      ),
      'emil-supplier-studio',
    );
  return (money: money, purchases: purchases);
}

/// What the invoices of [money] come to.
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
        seedStudioPeople(studio);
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

      final studio = DemoMoney(clock: () => demoSeedNow)..invoices.clear();
      seedStudioRoomHire(studio, demoSeedNow);
      expect(_total(studio.invoices), 11400);
      expect(studio.invoices.map((i) => i.memberId), {demoStudioEmilMemberId});

      final own = _emilsBusiness();
      expect(_total(own.money.invoices), 25000);
      expect(own.money.invoices, hasLength(10));
      final bills = await own.purchases.fetchPurchases('emils-business');
      expect(bills.map((b) => b.grossCents), [6000]);

      // Emil reads nothing of anybody else's room, and no customer or client of one side is known to the other
      final day = demoStudioMovedSaturday(demoSeedNow);
      final seen = await rooms.holds(demoStudioSpaceId, from: day, to: day.add(const Duration(days: 1)));
      expect([for (final h in seen) if (!h.mine) h.details], everyElement(isNull));
      await expectLater(rooms.record(demoStudioSpaceId, 'demo-room-reservation-dalia'), throwsA(isA<PostgrestException>()));
      expect(
        {for (final i in studio.invoices) i.memberId}.intersection({for (final i in own.money.invoices) i.memberId}),
        isEmpty,
      );
    }
  });
}
