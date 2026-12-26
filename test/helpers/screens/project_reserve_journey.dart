// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The steps of reserving a place from a project in the Demo, and what is held afterwards, for the tests that walk them.
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import '../demo_journey.dart';
import 'reserve_hub.dart' show seatCenter;

const reserveSizes = [Size(390, 1400), Size(1440, 1400)];

/// The way into the app's addresses from the page that is open.
GoRouter demoRouterOf(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Scaffold).first));

/// The address the app stands on.
String pathOf(WidgetTester tester) => demoRouterOf(tester).routeInformationProvider.value.uri.path;

/// Goes to [address] and waits until it stands.
Future<void> goTo(WidgetTester tester, String address) async {
  demoRouterOf(tester).go(address);
  await tester.pumpAndSettle();
}

/// Presses what has the key [key], brought into sight first.
Future<void> pressKey(WidgetTester tester, String key, {bool storage = false}) async {
  final button = find.byKey(storage ? PageStorageKey<String>(key) : ValueKey(key));
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// Books the free seat the booking page shows, as its own form does.
Future<void> bookShownSeat(WidgetTester tester) async {
  await tester.tapAt(seatCenter(tester));
  await tester.pump(kDoubleTapTimeout);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('booking-confirm')));
  await tester.pumpAndSettle();
}

/// The bookings of [journey] that were not there [before].
List<Reservation> bookingsMadeSince(DemoJourney journey, Set<String> before) => [
  for (final r in journey.fixture.reservations.reservations)
    if (!before.contains(r.id)) r,
];

/// The ids of the bookings of [journey] as they are now.
Set<String> bookingIds(DemoJourney journey) => {for (final r in journey.fixture.reservations.reservations) r.id};

const studio = 'ws-1', openHouseWork = '/money/projects/$demoOpenHouseId?part=work';

/// The container the open page reads from.
ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first), listen: false);

const fittingOut = 'fitting-out';

/// Files a project without work and without a last day.
Future<void> fileFittingOut(WidgetTester tester) => containerOf(tester).read(projectCommandProvider)(studio, 'create', {
  'id': fittingOut,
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
Future<void> endFittingOut(WidgetTester tester, String? ends) async {
  final door = containerOf(tester).read(projectCommandProvider);
  final row = ((await door(studio, 'projects', const {}))['projects']! as List)
      .cast<Map<String, Object?>>()
      .firstWhere((p) => p['id'] == fittingOut);
  await door(studio, 'update', {...row, 'ends': ends, 'expected_revision': row['revision']}..remove('revision'));
  containerOf(tester).invalidate(projectListProvider);
}

/// The events of the project [on] that name the booking [id].
Future<List<Map<String, Object?>>> eventsOfBooking(WidgetTester tester, String id, {String on = demoOpenHouseId}) async => [
  for (final e
      in ((await containerOf(tester).read(projectCommandProvider)(studio, 'entries', {'project': on}))['entries']!
              as List)
          .cast<Map<String, Object?>>())
    if (e case {'booking': {'id': final Object named}} when named == id) e,
];

/// Taps the way [key] to link a booking; where there are many they are opened first.
Future<void> linkBooking(WidgetTester tester, String key) async {
  if (find.byKey(ValueKey(key)).evaluate().isEmpty) await pressKey(tester, 'project-place-offers', storage: true);
  await pressKey(tester, key);
}

/// Reserves from the open house and answers the booking that was made.
Future<Reservation> reserveForOpenHouse(WidgetTester tester, DemoJourney journey) async {
  await goTo(tester, openHouseWork);
  final before = bookingIds(journey);
  await pressKey(tester, 'project-reserve');
  await bookShownSeat(tester);
  return bookingsMadeSince(journey, before).single;
}
