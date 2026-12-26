// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton gives two activities in the Demo, yoga with Pilates and French, each with its own room, people, prices
// and passes. A class says who gives it in the word of its activity, a private French lesson is given in the language room
// alone, the passes stand under the activity they are for, and each pays for its own classes. Two practitioners hire a room:
// Priya, a member who teaches there, at the member's rate, Emil, who has a business of his own, at the rate for everybody;
// Dalia, an employee, owes nothing.
// On a phone (390) and at the desk (1440).
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_activities.dart';
import 'package:deskilo/core/demo/seed/demo_studio_history_money.dart' show demoStudioHistoryOf;
import 'package:deskilo/core/demo/seed/demo_studio_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/money/providers/space_rental_providers.dart' show spaceRentalRepositoryProvider;
import 'package:deskilo/features/sessions/domain/session_room_hire.dart';
import 'package:deskilo/features/sessions/providers/class_price_providers.dart' show classPricesProvider;
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/demo_studio.dart';

const _yoga = 'Yoga Flow', _mat = 'Pilates Mat', _french = 'French for beginners', _lesson = 'Private French lesson';
const _ten = '10-class card', _frenchPass = 'Five French classes', _bothPass = 'Yoga and French, ten classes';

/// Priya teaches the French; nobody of the yoga does.
const _tutor = 'Priya Shah', _languageRoom = 'Language room';

Finder _key(String k) => find.byKey(ValueKey(k));

/// [text] in the details of the class that is open.
Finder _inDetails(String text) => find.descendant(of: _key('class-offer'), matching: find.textContaining(text));

/// What the element [key] says.
String? _said(WidgetTester tester, String key) => tester
    .widgetList<Text>(find.descendant(of: _key(key), matching: find.byType(Text), matchRoot: true))
    .map((t) => t.data)
    .firstOrNull;

/// The next class of the service called [service] that has a place left.
Future<BookableSession> _next(ProviderContainer read, String service) async {
  final now = read.read(clockProvider).now();
  final classes = await read.read(sessionBookingPortProvider)
      .upcoming(demoStudioSpaceId, from: now, to: now.add(const Duration(days: 21)));
  return classes.firstWhere((s) => s.serviceName == service && !s.appointment && s.placesLeft > 0,
      orElse: () => fail('the timetable has no $service'));
}

/// The studio as its owner reads it, without a page.
Future<({ProviderContainer read, DemoFixture fixture})> _studio() async {
  final fixture = DemoFixture.build()..revealStudio();
  final studio = fixture.workspaces.workspaces.firstWhere((w) => w.id == demoStudioSpaceId);
  final read = ProviderContainer(
    overrides: [...demoOverrides(fixture), currentWorkspaceProvider.overrideWith((ref) async => studio)],
  );
  addTearDown(read.dispose);
  addTearDown(read.listen(myMemberProvider, (_, _) {}).close);
  addTearDown(read.listen(serviceCategoryRepositoryProvider, (_, _) {}).close);
  await read.read(currentWorkspaceProvider.future);
  await read.read(enabledFeaturesProvider.future);
  await read.read(myMemberProvider.future);
  return (read: read, fixture: fixture);
}

/// The service of the studio called [name].
ServiceItem _service(DemoFixture fixture, String name) =>
    fixture.space(DemoSpaceKey.studio).money.services.singleWhere((s) => s.name == name);

/// Taps [finder] once it can be seen.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The rooms of the studio as [practitionerId] asks for them, at the studio's [rates] and over what it has [kept].
InMemorySessionRoomHire _roomsFor(String practitionerId, InMemorySessionRoomHire kept, List<PriceRuleLine> rates) =>
    demoRoomHire(
      caller: (_) => (manages: false, reserves: true, practitionerId: practitionerId),
      now: () => kTestNow,
      wall: (at) => tz.TZDateTime.from(at, workspaceLocationOf(demoStudioZone)),
      store: kept.reservations.store,
      hiredOut: (
        terms: (_) => demoHireRules('GBP', demoStudioZone),
        lines: (_) async => rates,
        finance: (_) => false,
        kept: kept.store,
        issue: null,
        bills: (_) => false,
      ),
    );

/// Opens the own rooms of the member [memberId] of the studio, who asks for [rooms].
Future<void> _asPractitioner(WidgetTester tester, String memberId, InMemorySessionRoomHire rooms) async {
  final studio = FakeWorkspaceRepository(workspaces: [demoStudioSpace()]);
  seedStudioPeople(studio, kTestNow);
  studio
    ..serverDefaultWorkspaceId = demoStudioSpaceId
    ..myMember = studio.otherMembers.singleWhere((m) => m.id == memberId);
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      ...standardTestOverrides(workspace: studio, sessionRoomReservations: rooms),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.reserveRooms}),
    ],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionMyRooms));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 844), Size(1440, 1000)]) {
    testWidgets('at ${size.width.toInt()} each activity has its word, its people and its passes', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final outer = await enterDemoStudio(tester);
      final ada = await pumpDemoStudio(tester, outer);
      Future<void> open(String location) async {
        ada.read(routerProvider).go(location);
        await tester.pumpAndSettle();
      }

      // the card of a class: who gives it in the word of its activity, its room and its price
      final prices = await ada.read(classPricesProvider(demoStudioSpaceId).future);
      for (final (service, said, room, price) in const [
        (_yoga, 'Teacher: Dalia Okafor', 'Studio A', 1200),
        (_french, 'Tutor: $_tutor', _languageRoom, 1600),
      ]) {
        final s = await _next(ada, service);
        await open('${Routes.sessionBooking}?session=${s.id}');
        expect(_inDetails(said), findsOneWidget, reason: service);
        expect(_inDetails(room), findsWidgets, reason: service);
        expect(prices[s.id]?.priceMinor, price, reason: service);
        // closed as a person closes it, before the next page
        Navigator.of(tester.element(_key('class-offer'))).pop();
        await tester.pumpAndSettle();
      }

      // the booking page of the appointments asks for a tutor, and offers Priya's times
      await open(Routes.sessionAppointment);
      final offered = await ada.read(appointmentPortProvider).services(demoStudioSpaceId);
      final lesson = offered.singleWhere((s) => s.name == _lesson);
      await tester.ensureVisible(_key('appointment-service-${lesson.id}'));
      await tester.tap(_key('appointment-service-${lesson.id}'));
      await tester.pumpAndSettle();
      expect(_said(tester, 'appointment-practitioner-title'), 'Tutor');
      expect(find.text(_tutor), findsWidgets);
      expect(find.text('Dalia Okafor'), findsNothing);

      // the passes stand under their activity, those of before under everything: on the page that keeps them, and in the
      // one catalogue where the studio has turned it on
      for (final (catalogue, page) in const [
        (false, Routes.sessionProducts),
        (true, Routes.sessionProducts),
        (true, Routes.useCatalogue),
      ]) {
        await open(Routes.sessionAppointment);
        await ada.read(workspaceRepositoryProvider)
            .setFeatureFlags(demoStudioSpaceId, {WorkspaceFeature.useCatalogue.dbKey: catalogue});
        ada.invalidate(myWorkspacesProvider);
        await tester.pumpAndSettle();
        await open(page);
        final passes = _key('use-catalogue-section-pass');
        expect(passes, catalogue ? findsOneWidget : findsNothing);
        final tops = <double>[];
        for (final (heading, pass) in const [
          ('Languages', _frenchPass),
          ('Several activities', _bothPass),
          ('All activities', _ten),
        ]) {
          for (final text in [find.text(heading), find.textContaining(pass)]) {
            final said = catalogue ? find.descendant(of: passes, matching: text) : text;
            expect(said, findsWidgets, reason: '$page, $catalogue: $heading');
            tops.add(tester.getTopLeft(said.first).dy);
          }
        }
        expect(tops, [...tops]..sort(), reason: 'each heading over its own passes');
        expect(tester.takeException(), isNull);
      }
    });
  }

  for (final size in const [Size(390, 844), Size(1440, 1000)]) {
    testWidgets('at ${size.width.toInt()} Priya hires a room at the member\'s rate, Emil at the rate for everybody', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Ada's studio: its rates, what is reserved there and at which price
      final outer = await enterDemoStudio(tester);
      final ada = await pumpDemoStudio(tester, outer);
      final kept = ada.read(sessionRoomReservationPortProvider) as InMemorySessionRoomHire;
      final rates = await ada.read(spaceRentalRepositoryProvider).lines(demoStudioSpaceId);

      final hired = <(String, String, String, int)>[];
      for (final (memberId, practitionerId, price, weeks) in const [
        (demoStudioTutorMemberId, demoStudioTutorId, 1200, 1),
        (demoStudioEmilMemberId, 'demo-studio-emil', 1800, 2),
      ]) {
        // what is reserved now, not what the studio starts with
        List<RoomHoldDetails> reserved() => [
          for (final k in kept.reservations.store.kept)
            if (k.details.reservationId.startsWith('room-reservation-')) k.details,
        ];
        final before = {for (final r in reserved()) r.reservationId};
        await _asPractitioner(tester, memberId, _roomsFor(practitionerId, kept, rates));
        for (var n = 0; n < weeks; n++) {
          await _tap(tester, _key('my-rooms-week-after'));
        }
        await _tap(tester, _key('room-reserve-open'));
        await _tap(tester, _key('room-reserve-purpose-own_work'));
        await _tap(tester, _key('room-reserve-room-$demoTreatmentRoomId'));
        expect(find.descendant(of: _key('room-hire-price'), matching: find.text('Price: £${price ~/ 100}.00')), findsOneWidget,
            reason: practitionerId);
        await _tap(tester, _key('room-reserve-submit'));

        final made = reserved().singleWhere((r) => !before.contains(r.reservationId));
        expect(made.practitionerId, practitionerId);
        hired.add((made.reservationId, practitionerId, memberId, price));
      }

      // Ada reads both prices with the reservations, and whom each is invoiced to
      final again = await pumpDemoStudio(tester, outer);
      final hire = again.read(sessionRoomHirePortProvider);
      for (final (reservationId, practitionerId, memberId, price) in hired) {
        final terms = (await hire.record(demoStudioSpaceId, reservationId)).terms!;
        expect((terms.unit, terms.units, terms.unitPriceMinor, terms.amountMinor), (PriceUnit.hour, 1, price, price));
        expect(kept.store.customers[practitionerId], memberId, reason: 'the member the room is invoiced to');
      }
      expect(tester.takeException(), isNull);
    });
  }

  test('Dalia, whom the studio employs, owes nothing for a room', () async {
    final (:read, fixture: _) = await _studio();
    final kept = read.read(sessionRoomReservationPortProvider) as InMemorySessionRoomHire;
    final rates = await read.read(spaceRentalRepositoryProvider).lines(demoStudioSpaceId);
    final from = kTestNow.add(const Duration(days: 3));
    final asked = (workspaceId: demoStudioSpaceId, roomId: demoTreatmentRoomId, from: from,
        to: from.add(const Duration(hours: 1)), practitionerId: 'demo-studio-dalia', reservationId: null);
    expect(await kept.quote(asked), isA<RoomHireNothing>(), reason: 'as the studio reads it');
    for (final (who, nothing) in const [('demo-studio-dalia', true), (demoStudioTutorId, false)]) {
      final quote = await _roomsFor(who, kept, rates).quote((workspaceId: demoStudioSpaceId, roomId: demoTreatmentRoomId,
          from: from, to: from.add(const Duration(hours: 1)), practitionerId: null, reservationId: null));
      expect(quote is RoomHireNothing, nothing, reason: who);
    }
  });

  test('a price asked for nobody in particular is the rate for everybody, never the member\'s', () async {
    final (:read, fixture: _) = await _studio();
    final from = DateTime.utc(2027, 3, 1, 9);
    final quote = await read.read(spaceRentalRepositoryProvider).quote(demoStudioSpaceId,
        (kind: RentalPlaceKind.sessionRoom, id: demoTreatmentRoomId), from, from.add(const Duration(hours: 2)));
    expect((quote!.unitPriceMinor, quote.amountMinor), (1800, 3600));
  });

  for (final (pass, yoga, french) in const [
    (_frenchPass, false, true),
    (_bothPass, true, true),
    (_ten, true, true),
  ]) {
    test('the pass "$pass" pays for ${[if (yoga) 'yoga', if (french) 'French'].join(' and ')}', () async {
      final (:read, :fixture) = await _studio();
      // a customer who holds nothing but the pass given here, and has no class ahead
      final history = demoStudioHistoryOf(fixture.space(DemoSpaceKey.studio).money)!;
      final who = history.customers
          .firstWhere((c) => c.left == null && demoStudioHeldBy(history, c.id).isEmpty &&
              !history.coming.any((b) => b.customerId == c.id))
          .id;
      final product = (await read.read(sessionProductRepositoryProvider).products(demoStudioSpaceId))
          .singleWhere((p) => p.name == pass);
      await read.read(deskTasksPortProvider).grant(demoStudioSpaceId, requestId: 'g', holderId: who, productId: product.id,
          reason: 'A first go');
      for (final (service, pays) in [(_yoga, yoga), (_mat, yoga), (_french, french)]) {
        final s = await _next(read, service);
        await read.read(sessionBookingPortProvider)
            .book(demoStudioSpaceId, requestId: s.id, sessionId: s.id, memberId: who);
        final places = (await read.read(sessionRosterPortProvider).roster(demoStudioSpaceId, s.id)).places;
        final paid = places.singleWhere((p) => p.memberId == who).payment!;
        expect((paid.paidBy != null, paid.openMinor), (pays, pays ? null : s.serviceName == _yoga ? 1200 : 1400),
            reason: service);
      }
    });
  }

  test('a private French lesson is given in the room of its activity, wherever that is', () async {
    final (:read, :fixture) = await _studio();
    final lesson = _service(fixture, _lesson), appointments = read.read(appointmentPortProvider);
    final now = read.read(clockProvider).now();
    final times = <FreeTime>[
      for (var d = 1; d <= 7; d++)
        ...await appointments.freeTimes(demoStudioSpaceId, serviceId: lesson.id, day: DateTime(now.year, now.month, now.day + d)),
    ];
    expect(times, isNotEmpty);
    /// Books the time [t] and answers the room it is given in.
    Future<String?> roomOf(FreeTime t) async {
      final done = await appointments.book(demoStudioSpaceId, requestId: '${t.startsAt}', serviceId: lesson.id,
          startsAt: t.startsAt, memberId: 'brighton-customer-hughes');
      final all = await read.read(sessionBookingPortProvider)
          .upcoming(demoStudioSpaceId, from: t.startsAt, to: t.endsAt);
      return all.singleWhere((s) => s.id == done.sessionId).roomName;
    }

    for (final t in times.take(times.length - 1)) {
      expect(await roomOf(t), _languageRoom, reason: '${t.startsAt}');
    }
    // the activity moves to the Treatment room: so does the lesson
    final categories = read.read(serviceCategoryRepositoryProvider);
    final languages = (await categories.categories(demoStudioSpaceId)).singleWhere((c) => c.id == lesson.categoryId);
    final treatment = (await read.read(sessionResourceRepositoryProvider).rooms(demoStudioSpaceId))
        .singleWhere((r) => r.name == 'Treatment room');
    await categories.save(demoStudioSpaceId, id: languages.id, label: languages.label, requestId: 'm',
        activity: {'room_ids': [treatment.id]});
    expect(await roomOf(times.last), 'Treatment room');
  });

  test('the general categories stay, and each activity names its own room and people', () async {
    final (:read, :fixture) = await _studio();
    final categories = await read.read(serviceCategoryRepositoryProvider).categories(demoStudioSpaceId);
    expect([for (final c in categories) if (!c.isActivity) c.label], ['Desks', 'Rooms', 'Events']);
    final [yoga, french] = [for (final c in categories) if (c.isActivity) c];
    expect(_service(fixture, _yoga).categoryId, yoga.id);
    expect(_service(fixture, _french).categoryId, french.id);
    expect((yoga.activity.variant, french.activity.variant), ('studio', 'languages'));
    expect(yoga.activity.roomIds!.intersection(french.activity.roomIds!), isEmpty);
    expect(yoga.activity.practitionerIds!.intersection(french.activity.practitionerIds!), isEmpty);
  });
}
