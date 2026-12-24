// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 and #4356 on a phone (390 wide), and the panel for a client at the desk -- a walk-in from a session's roster: a new client named, added and checked in at
// once, the row on the roster; a returning client found by name. And Roster's way to an appointment booked for a client:
// the client found, the practitioner always named (no "anyone"), a free time, Book; the booking goes to the clients
// port with the client chosen; nothing is booked while no client is named.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_client_booking.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/presentation/session_client_picker.dart';
import 'package:deskilo/features/sessions/providers/client_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/board_finders.dart';
import '../../helpers/mock_providers.dart';

const _yoga = 'demo-roster-session-yoga';
final _start = kTestNow.add(const Duration(days: 1)).toUtc();
const _camille = SessionClient(memberId: 'm-camille', name: 'Camille Roux');

class _Clients implements SessionClientsPort {
  final List<({String practitionerId, ClientChoice client})> booked = [];

  @override
  Future<List<SessionClient>> find(String workspaceId, String query) async =>
      'camille roux'.contains(query.toLowerCase()) ? const [_camille] : const [];

  @override
  Future<List<AppointmentService>> options(String workspaceId) async => const [
    AppointmentService(
      id: 'svc-massage',
      name: 'Massage',
      durationMinutes: 60,
      practitioners: [AppointmentPractitioner(id: 'p-emil', name: 'Emil Brandt')],
    ),
  ];

  @override
  Future<ClientAppointmentAnswer> bookForClient(String workspaceId, {required String requestId, required String serviceId,
      required String practitionerId, required DateTime startsAt, required ClientChoice client}) async {
    booked.add((practitionerId: practitionerId, client: client));
    return ClientAppointmentAnswer(
      appointment: AppointmentAnswer(
        booking: const SessionBookingAnswer(bookingId: 'b-1', state: SessionBookingState.booked),
        sessionId: 's-1',
        practitionerId: practitionerId,
        startsAt: startsAt,
        endsAt: startsAt.add(const Duration(hours: 1)),
      ),
      memberId: 'm-camille',
      client: client.display,
    );
  }
}

class _Times implements AppointmentPort {
  @override
  Future<List<FreeTime>> freeTimes(String workspaceId, {required String serviceId, String? practitionerId,
      required DateTime day}) async =>
      [FreeTime(practitionerId: 'p-emil', startsAt: _start, endsAt: _start.add(const Duration(hours: 1)))];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<InMemorySessionRoster> _pump(WidgetTester tester, _Clients clients, String route, {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seed = demoSessionRosters(kTestNow);
  final roster = InMemorySessionRoster(sessions: seed.sessions, mine: seed.mine, now: () => kTestNow);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: roster),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        sessionClientsPortProvider.overrideWithValue(clients),
        clientBookingPortProvider.overrideWithValue(InMemoryClientBooking(roster, appointments: clients.options)),
        appointmentPortProvider.overrideWithValue(_Times()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
  return roster;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Types [text] into the field with [label] and waits past the search's pause.
Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.enterText(find.widgetWithText(TextField, label), text);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a new client walks in: added and checked in at once, on the roster', (tester) async {
    final roster = await _pump(tester, _Clients(), Routes.sessionRosterOf(_yoga));
    await _tap(tester, _key('roster-add-client'));
    expect(find.byType(SessionClientPicker), findsOneWidget);
    await _tap(tester, _key('client-new'));
    await tester.enterText(find.widgetWithText(TextField, 'First name'), 'Anna');
    await tester.enterText(find.widgetWithText(TextField, 'Last name'), 'Weber');
    await _tap(tester, _key('add-client-submit'));
    expect(find.text('Anna Weber is added and checked in.'), findsOneWidget);
    final anna = (await roster.roster('ws', _yoga)).places.singleWhere((p) => p.person == 'Anna Weber');
    expect(anna.state, RosterPlaceState.attended);
    expect(_key('roster-place-${anna.bookingId}'), findsOneWidget);
  });

  testWidgets('a walk-in with no client named sends nothing and says why', (tester) async {
    final roster = await _pump(tester, _Clients(), Routes.sessionRosterOf(_yoga));
    final before = (await roster.roster('ws', _yoga)).places.length;
    await _tap(tester, _key('roster-add-client'));
    await _tap(tester, _key('add-client-submit'));
    expect(find.text('Choose a client, or enter a new client\'s name.'), findsOneWidget);
    expect((await roster.roster('ws', _yoga)).places.length, before);
  });

  testWidgets('a returning client is found by name and booked with the practitioner named, never "anyone"',
      (tester) async {
    final clients = _Clients();
    await _pump(tester, clients, Routes.sessionRoster);
    await _tap(tester, _key('appointment-for-client'));
    // classes and appointments are both offered: the appointment is chosen from the list
    await _tap(tester, _key('client-service-svc-massage'));
    expect(_key('appointment-anyone'), findsNothing);
    expect(_key('appointment-practitioner-p-emil'), findsOneWidget);
    await _type(tester, 'Client\'s name', 'cam');
    await _tap(tester, _key('client-m-camille'));
    expect(find.text('Client: Camille Roux'), findsOneWidget);
    await _tap(tester, _key('appointment-day-1'));
    await _tap(tester, find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('appointment-time-')).first);
    await _tap(tester, _key('appointment-confirm'));
    expect(clients.booked.single.practitionerId, 'p-emil');
    expect(clients.booked.single.client, isA<ExistingClient>());
    expect(_key('appointment-confirm'), findsNothing, reason: 'booked: back on Roster');
  });

  testWidgets('without a client named, nothing is booked', (tester) async {
    final clients = _Clients();
    await _pump(tester, clients, '${Routes.sessionAppointmentForClient}?service=svc-massage');
    await _tap(tester, _key('appointment-day-1'));
    await _tap(tester, find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('appointment-time-')).first);
    await _tap(tester, _key('appointment-confirm'));
    expect(clients.booked, isEmpty);
    expect(find.text('Choose a client, or enter a new client\'s name.'), findsOneWidget);
  });

  testWidgets('at the desk the panel for a client fits: the client, the service and the practitioner in one column',
      (tester) async {
    await _pump(tester, _Clients(), Routes.sessionAppointmentForClient, size: const Size(1440, 900));
    expect(tester.takeException(), isNull);
    // at the desk the page is the appointments' board; Book for a client opens the panel beside it
    await pressBoardTool(tester, 'new');
    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(TextField, 'Client\'s name'), findsOneWidget);
    expect(_key('appointment-practitioner-p-emil'), findsOneWidget);
  });
}
