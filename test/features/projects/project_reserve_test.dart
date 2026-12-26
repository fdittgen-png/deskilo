// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place reserved from a project, walked through the whole app of the Demo at the width of a phone and of a desk: the event
// that is made of the booking, the event that could not be filed and is offered afterwards, a booking that waits, one that
// was cancelled, and who is offered nothing of it.
import 'package:deskilo/app/project_places/project_places_wiring.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoKesslerProjectId;
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/booking_made_provider.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_journey.dart';
import '../../helpers/screens/demo_journeys.dart';
import '../../helpers/screens/reserve_hub.dart' show seatCenter;

const _sizes = [Size(390, 1400), Size(1440, 1400)];

/// The way into the app's addresses from the page that is open.
GoRouter _router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Scaffold).first));

/// The address the app stands on.
String _path(WidgetTester tester) => _router(tester).routeInformationProvider.value.uri.path;

/// Goes to [address] and waits until it stands.
Future<void> _go(WidgetTester tester, String address) async {
  _router(tester).go(address);
  await tester.pumpAndSettle();
}

/// Presses what has the key [key], brought into sight first.
Future<void> _press(WidgetTester tester, String key) async {
  final button = find.byKey(ValueKey(key));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// Books the free seat the booking page shows, as its own form does.
Future<void> _book(WidgetTester tester) async {
  await tester.tapAt(seatCenter(tester));
  await tester.pump(kDoubleTapTimeout);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('booking-confirm')));
  await tester.pumpAndSettle();
}

/// The bookings of [journey] that were not there [before].
List<Reservation> _made(DemoJourney journey, Set<String> before) => [
  for (final r in journey.fixture.reservations.reservations)
    if (!before.contains(r.id)) r,
];

/// The ids of the bookings of [journey] as they are now.
Set<String> _ids(DemoJourney journey) => {for (final r in journey.fixture.reservations.reservations) r.id};

const _ws = 'ws-1', _work = '/money/projects/$demoOpenHouseId?part=work';

/// The container the open page reads from.
ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first), listen: false);

const _fitting = 'fitting-out';

/// Files a project without work and without a last day.
Future<void> _newProject(WidgetTester tester) => _container(tester).read(projectCommandProvider)(_ws, 'create', {
  'id': _fitting,
  'title': 'Fitting out',
  'category': '',
  'category_id': null,
  'customer': 'demo-customer-lumi',
  'starts': '2020-01-01',
  'ends': null,
  'hours': null,
  'budget': null,
});

/// Says that this project ends on [ends], or that it goes on: a booking of today lies outside it once it is over.
Future<void> _endOn(WidgetTester tester, String? ends) async {
  final door = _container(tester).read(projectCommandProvider);
  final row = ((await door(_ws, 'projects', const {}))['projects']! as List)
      .cast<Map<String, Object?>>()
      .firstWhere((p) => p['id'] == _fitting);
  await door(_ws, 'update', {...row, 'ends': ends, 'expected_revision': row['revision']}..remove('revision'));
  _container(tester).invalidate(projectListProvider);
}

/// The events of the project [on] that name the booking [id].
Future<List<Map<String, Object?>>> _eventsOf(WidgetTester tester, String id, {String on = demoOpenHouseId}) async => [
  for (final e
      in ((await _container(tester).read(projectCommandProvider)(_ws, 'entries', {'project': on}))['entries']!
              as List)
          .cast<Map<String, Object?>>())
    if (e case {'booking': {'id': final Object named}} when named == id) e,
];

/// Taps the way [key] to link a booking; where there are many they are opened first.
Future<void> _link(WidgetTester tester, String key) async {
  if (find.byKey(ValueKey(key)).evaluate().isEmpty) await _press(tester, 'project-place-offers');
  await _press(tester, key);
}

/// Reserves from the open house and answers the booking that was made.
Future<Reservation> _reserve(WidgetTester tester, DemoJourney journey) async {
  await _go(tester, _work);
  final before = _ids(journey);
  await _press(tester, 'project-reserve');
  await _book(tester);
  return _made(journey, before).single;
}

void main() {
  for (final size in _sizes) {
    final wide = size.width.toInt();

    testWidgets('$wide px: a place reserved from the project stands on it as an event', (tester) async {
      final journey = await pumpDemo(tester, openHub: false, size: size);
      await _go(tester, '/money/projects/$demoOpenHouseId?part=work');
      final before = _ids(journey);
      await _press(tester, 'project-reserve');
      expect(_path(tester), '/reserve');
      expect(find.byKey(const ValueKey('project-reserve-line')), findsOneWidget);

      await _book(tester);
      final booking = _made(journey, before).single;
      expect(_path(tester), '/money/projects/$demoOpenHouseId');
      expect(find.byKey(ValueKey('project-booking-${booking.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('project-place-offer-${booking.id}')), findsNothing);
    });

    testWidgets('$wide px: a member reserves from Time and comes back to it', (tester) async {
      final journey = await pumpDemo(tester, persona: DemoPersona.member, openHub: false, size: size);
      await _go(tester, '/time');
      final before = _ids(journey);
      await _press(tester, 'project-reserve');
      expect(_path(tester), '/reserve');
      await _book(tester);
      final booking = _made(journey, before).single;
      expect(_path(tester), '/time');
      expect(find.byKey(ValueKey('project-booking-${booking.id}')), findsOneWidget);
    });
  }

  for (final size in _sizes) {
    final wide = size.width.toInt();

    testWidgets('$wide px: when the event cannot be filed the booking stands, and is linked afterwards', (tester) async {
      final journey = await pumpDemo(tester, openHub: false, size: size);
      await _newProject(tester);
      await _go(tester, '/money/projects/$_fitting?part=work');
      final before = _ids(journey);
      await _press(tester, 'project-reserve');
      await _endOn(tester, '2020-01-02');
      await _book(tester);
      final booking = _made(journey, before).single;
      expect(_path(tester), '/reserve');
      expect(find.textContaining('Your booking stands'), findsOneWidget);
      expect(find.textContaining('outside the dates of the project'), findsOneWidget);
      expect(await _eventsOf(tester, booking.id, on: _fitting), isEmpty);

      await _endOn(tester, null);
      await _press(tester, 'project-reserve-back');
      expect(_path(tester), '/money/projects/$_fitting');
      await _link(tester, 'project-place-link-${booking.id}');
      expect(find.byKey(ValueKey('project-booking-${booking.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('project-place-offer-${booking.id}')), findsNothing);
      expect(_made(journey, before), hasLength(1));
    });

    testWidgets('$wide px: a cancelled booking is said on its event, and taking the event out leaves the booking', (
      tester,
    ) async {
      final journey = await pumpDemo(tester, openHub: false, size: size);
      final booking = await _reserve(tester, journey);
      final event = (await _eventsOf(tester, booking.id)).single['id'];

      await _press(tester, 'project-entry-remove-$event');
      expect(find.textContaining('The booking of the place stays'), findsOneWidget);
      expect(find.byKey(const ValueKey('project-remove-booking')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('project-remove-confirm')));
      await tester.pumpAndSettle();
      expect(await _eventsOf(tester, booking.id), isEmpty);
      expect(journey.fixture.reservations.reservations.firstWhere((r) => r.id == booking.id).isActive, isTrue);

      await _link(tester, 'project-place-link-${booking.id}');
      await journey.fixture.reservations.cancel(booking.id);
      _container(tester).invalidate(projectWorkProvider);
      await tester.pumpAndSettle();
      expect(await _eventsOf(tester, booking.id), hasLength(1));
      expect(find.text('The booking of the place was cancelled'), findsOneWidget);
    });
  }

  testWidgets('time made of the event keeps the times of its booking, which its form shows and does not ask', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    final booking = await _reserve(tester, journey);
    await _press(tester, 'project-entry-log-${(await _eventsOf(tester, booking.id)).single['id']}');
    expect(find.byKey(const ValueKey('project-booked-times')), findsOneWidget);
    expect(find.byKey(const ValueKey('project-field-minutes')), findsNothing);
    expect(find.byKey(const ValueKey('project-field-day')), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('project-booked-times')),
        matching: find.byKey(ValueKey('project-booking-open-${booking.id}')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('trying again files the event of the same booking, and once', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    await _newProject(tester);
    await _go(tester, '/money/projects/$_fitting?part=work');
    final before = _ids(journey);
    await _press(tester, 'project-reserve');
    await _endOn(tester, '2020-01-02');
    await _book(tester);
    await _endOn(tester, null);
    await _press(tester, 'project-reserve-retry');
    final booking = _made(journey, before).single;
    expect(_path(tester), '/money/projects/$_fitting');

    // asked once more under another id: the project has the booking already
    await _container(tester)
        .read(projectActionsProvider)
        .addBooked(_ws, project: _fitting, reservation: booking.id, place: 'Desk');
    expect(await _eventsOf(tester, booking.id, on: _fitting), hasLength(1));
  });

  testWidgets('a booking that waits for a decision files no event and is offered once it stands', (tester) async {
    final fixture = (await pumpDemo(tester, persona: DemoPersona.member, openHub: false)).fixture;
    const asked = 'demo-room-request', offer = ValueKey('project-place-offer-$asked');
    await _go(tester, '/time');
    expect(find.byKey(const ValueKey('project-reserve')), findsOneWidget);
    expect(find.byKey(offer), findsNothing);
    await _press(tester, 'project-reserve');
    _container(tester).read(bookingsMadeProvider.notifier).tell(asked);
    await tester.pumpAndSettle();
    expect(find.textContaining('The booking waits for a decision'), findsOneWidget);
    expect(_path(tester), '/reserve');

    fixture.becomePersona(DemoPersona.owner);
    await fixture.events.respond('$asked-event', accept: true);
    fixture.becomePersona(DemoPersona.member);
    _container(tester).invalidate(eventsProvider);
    await _press(tester, 'project-reserve-back');
    expect(_path(tester), '/time');
    await _link(tester, 'project-place-link-$asked');
    expect(find.byKey(offer), findsNothing);
    expect(find.byKey(const ValueKey('project-booking-$asked')), findsOneWidget);
  });

  testWidgets('many bookings without a project do not push its work off the page', (tester) async {
    await pumpDemo(tester, openHub: false);
    await _go(tester, _work);
    Finder offers() => find.byWidgetPredicate((w) => '${w.key}'.contains('project-place-link-'));
    expect(offers(), findsNothing);
    await _press(tester, 'project-place-offers');
    expect(offers().evaluate().length, greaterThan(3));
  });

  testWidgets('booking without the project files nothing', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    await _go(tester, _work);
    final before = _ids(journey);
    await _press(tester, 'project-reserve');
    await _press(tester, 'project-reserve-leave');
    expect(find.byKey(const ValueKey('project-reserve-line')), findsNothing);
    await _book(tester);
    expect(_path(tester), '/reserve');
    expect(await _eventsOf(tester, _made(journey, before).single.id), isEmpty);
  });

  testWidgets('a booking made while the person is on another page is none for the project', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    await _go(tester, _work);
    await _press(tester, 'project-reserve');
    await _go(tester, _work);
    final other = journey.fixture.reservations.reservations.first.id;
    _container(tester).read(bookingsMadeProvider.notifier).tell(other);
    await tester.pumpAndSettle();
    expect(await _eventsOf(tester, other), isEmpty);
  });

  testWidgets('a business without places offers none on its project', (tester) async {
    await pumpDemo(tester, persona: DemoPersona.member, openHub: false);
    await enterFromMyPlaces(tester, 'ws-10');
    await tester.pumpAndSettle();
    await _go(tester, '/money/projects/$demoKesslerProjectId?part=work');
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
