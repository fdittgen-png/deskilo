// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What else can happen to a place reserved for a project: trying again, a booking that waits for a decision, many bookings,
// one that has nothing to do with the project, and who is offered nothing.
import 'dart:async';

import 'package:deskilo/app/project_places/project_places_wiring.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoKesslerProjectId;
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/projects/presentation/project_places_part.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/reservations/providers/booking_made_provider.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../helpers/screens/demo_journeys.dart';
import '../../helpers/screens/project_reserve_journey.dart';

void main() {
  testWidgets('trying again files the event of the same booking, and once', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    await fileFittingOut(tester);
    await goTo(tester, '/money/projects/$fittingOut?part=work');
    final before = bookingIds(journey);
    await pressKey(tester, 'project-reserve');
    await endFittingOut(tester, '2020-01-02');
    await bookShownSeat(tester);
    await endFittingOut(tester, null);
    await pressKey(tester, 'project-reserve-retry');
    final booking = bookingsMadeSince(journey, before).single;
    expect(pathOf(tester), '/money/projects/$fittingOut');

    // asked once more under another id: the project has the booking already
    await containerOf(tester)
        .read(projectActionsProvider)
        .addBooked(studio, project: fittingOut, reservation: booking.id, place: 'Desk');
    expect(await eventsOfBooking(tester, booking.id, on: fittingOut), hasLength(1));
  });

  testWidgets('a booking that waits for a decision files no event and is offered once it stands', (tester) async {
    final fixture = (await pumpDemo(tester, persona: DemoPersona.member, openHub: false)).fixture;
    const asked = 'demo-room-request', offer = ValueKey('project-place-offer-$asked');
    await goTo(tester, '/time');
    expect(find.byKey(const ValueKey('project-reserve')), findsOneWidget);
    expect(find.byKey(offer), findsNothing);
    await pressKey(tester, 'project-reserve');
    containerOf(tester).read(bookingsMadeProvider.notifier).tell(asked);
    await tester.pumpAndSettle();
    expect(find.textContaining('The booking waits for a decision'), findsOneWidget);
    expect(pathOf(tester), '/reserve');

    fixture.becomePersona(DemoPersona.owner);
    await fixture.events.respond('$asked-event', accept: true);
    fixture.becomePersona(DemoPersona.member);
    containerOf(tester).invalidate(eventsProvider);
    await pressKey(tester, 'project-reserve-back');
    expect(pathOf(tester), '/time');
    await linkBooking(tester, 'project-place-link-$asked');
    expect(find.byKey(offer), findsNothing);
    expect(find.byKey(const ValueKey('project-booking-$asked')), findsOneWidget);
  });

  testWidgets('with several projects the person says which one the place is for', (tester) async {
    await pumpDemo(tester, openHub: false);
    await goTo(tester, openHouseWork);
    unawaited(
      Navigator.of(tester.element(find.byKey(const ValueKey('project-reserve')))).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(
            body: SingleChildScrollView(
              child: ProjectPlacesPart(
                targets: [
                  (id: demoOpenHouseId, title: 'Open house', starts: '2020-01-01', ends: null),
                  (id: fittingOut, title: 'Fitting out', starts: '2020-01-01', ends: null),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await pressKey(tester, 'project-reserve');
    expect(find.byType(ProjectPlaceChoice), findsOneWidget);
    await pressKey(tester, 'project-place-target-$fittingOut');
    expect(pathOf(tester), '/reserve');
    expect(demoRouterOf(tester).routeInformationProvider.value.uri.queryParameters['project'], fittingOut);
  });

  testWidgets('many bookings without a project do not push its work off the page', (tester) async {
    await pumpDemo(tester, openHub: false);
    await fileFittingOut(tester);
    await goTo(tester, openHouseWork);
    Finder offers() => find.byWidgetPredicate((w) => '${w.key}'.contains('project-place-link-'));
    expect(offers(), findsNothing);
    await pressKey(tester, 'project-place-offers', storage: true);
    expect(offers().evaluate().length, greaterThan(3));

    // another project after the page was scrolled: what the page keeps of the scroll and of the tile is not mixed up
    await tester.ensureVisible(offers().last);
    await tester.pumpAndSettle();
    await goTo(tester, '/money/projects/$fittingOut?part=work');
    expect(tester.takeException(), isNull);
    expect(find.byKey(const PageStorageKey<String>('project-place-offers')), findsOneWidget);
  });

  testWidgets('a repeat files no event by itself and says where its bookings are linked', (tester) async {
    await pumpDemo(tester, openHub: false);
    await goTo(tester, openHouseWork);
    await pressKey(tester, 'project-reserve');
    containerOf(tester).read(bookingsMadeProvider.notifier).tell(null);
    await tester.pumpAndSettle();
    expect(find.textContaining('Several bookings were made'), findsOneWidget);
    await pressKey(tester, 'project-reserve-back');
    expect(pathOf(tester), '/money/projects/$demoOpenHouseId');
  });

  testWidgets('booking without the project files nothing', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    await goTo(tester, openHouseWork);
    final before = bookingIds(journey);
    await pressKey(tester, 'project-reserve');
    await pressKey(tester, 'project-reserve-leave');
    expect(find.byKey(const ValueKey('project-reserve-line')), findsNothing);
    await bookShownSeat(tester);
    expect(pathOf(tester), '/reserve');
    expect(await eventsOfBooking(tester, bookingsMadeSince(journey, before).single.id), isEmpty);
  });

  testWidgets('a booking made while the person is on another page is none for the project', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    await goTo(tester, openHouseWork);
    await pressKey(tester, 'project-reserve');
    await goTo(tester, openHouseWork);
    final other = journey.fixture.reservations.reservations.first.id;
    containerOf(tester).read(bookingsMadeProvider.notifier).tell(other);
    await tester.pumpAndSettle();
    expect(await eventsOfBooking(tester, other), isEmpty);
  });

  testWidgets('a business without places offers none on its project', (tester) async {
    await pumpDemo(tester, persona: DemoPersona.member, openHub: false);
    await enterFromMyPlaces(tester, 'ws-10');
    await tester.pumpAndSettle();
    await goTo(tester, '/money/projects/$demoKesslerProjectId?part=work');
    expect(find.byKey(const ValueKey('project-add-event')), findsOneWidget);
    expect(find.byKey(const ValueKey('project-reserve')), findsNothing);
  });

  for (final (:features, :rights, :offered) in [
    (features: {WorkspaceFeature.placeBooking}, rights: {WorkspacePermission.makeReservations}, offered: true),
    (features: {WorkspaceFeature.placeBooking}, rights: <WorkspacePermission>{}, offered: false),
    (features: <WorkspaceFeature>{}, rights: {WorkspacePermission.makeReservations}, offered: false),
  ]) {
    testWidgets('a place is offered with ${features.length} function and ${rights.length} right: $offered', (tester) async {
      late bool answer;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            enabledFeaturesSyncProvider.overrideWithValue(features),
            myPermissionsProvider.overrideWithValue(rights),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              answer = mayBookPlaces(ref);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(answer, offered);
    });
  }
}
