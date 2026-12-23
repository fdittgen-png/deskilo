// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Book for a client: classes only, appointments only, both, and nothing to book with and without the right to make a
// service; the way there with the appointments off; and the layout of a phone, a tablet and the desk.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_client_booking.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/client_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart' show sessionClientsPortProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _phone = Size(390, 844);
const _tablet = Size(768, 1024);
const _wide = Size(1440, 900);
const _massage = AppointmentService(
  id: 'massage',
  name: 'Massage',
  durationMinutes: 60,
  practitioners: [AppointmentPractitioner(id: 'p-emil', name: 'Emil Brandt')],
);

/// Finds Camille by name.
class _Clients implements SessionClientsPort {
  @override
  Future<List<SessionClient>> find(String workspaceId, String query) async =>
      const [SessionClient(memberId: 'camille', name: 'Camille Roux')];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Opens [route] of a business with [classes] coming dates of Yin yoga and [appointments].
Future<InMemorySessionRoster> _pump(
  WidgetTester tester, {
  Size size = _phone,
  int classes = 2,
  List<AppointmentService> appointments = const [],
  Set<WorkspacePermission> held = const {WorkspacePermission.manageReservations, WorkspacePermission.viewRoster},
  Set<WorkspaceFeature>? features,
  String route = Routes.sessionAppointmentForClient,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final roster = InMemorySessionRoster(
    sessions: [
      for (var i = 1; i <= classes; i++)
        if (kTestNow.add(Duration(days: 7 * i)) case final starts)
          SessionRoster(
            sessionId: 'yin-$i',
            startsAt: starts,
            endsAt: starts.add(const Duration(hours: 1)),
            state: RosterSessionState.scheduled,
            service: 'Yin yoga',
            practitioner: 'Ana',
            capacity: 12,
            places: const [],
          ),
    ],
    mine: const {},
    now: () => kTestNow,
  )..checkInOpens = const Duration(minutes: 30);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: roster),
        enabledFeaturesSyncProvider.overrideWithValue(features ?? (WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy))),
        myPermissionsProvider.overrideWithValue(held),
        sessionClientsPortProvider.overrideWithValue(_Clients()),
        clientBookingPortProvider.overrideWithValue(
          InMemoryClientBooking(roster, appointments: (_) async => appointments),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await _settle(tester);
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await _settle(tester);
  return roster;
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Lets reads answer and transitions end.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await _settle(tester);
  await tester.tap(finder);
  await _settle(tester);
}

void main() {
  for (final size in const [_phone, _tablet, _wide]) {
    final width = size.width.toInt();
    testWidgets('at $width: classes only, a class leads to its dates and a date to the sheet', (tester) async {
      final roster = await _pump(tester, size: size);
      expect(find.text('2 coming dates'), findsOneWidget);
      expect(_key('client-services-classes'), findsNothing, reason: 'one kind needs no heading');
      expect(_key('client-date-yin-1'), size == _phone ? findsNothing : findsOneWidget, reason: 'dates beside the list');
      if (size == _phone) await _tap(tester, _key('client-service-Yin yoga'));
      expect(find.text('Ana · Places taken: 0 of 12'), findsNWidgets(2));
      await _tap(tester, _key('client-date-yin-2'));
      await tester.enterText(find.widgetWithText(TextField, "Client's name"), 'cam');
      await tester.pump(const Duration(milliseconds: 400));
      await _settle(tester);
      await _tap(tester, _key('client-camille'));
      await _tap(tester, _key('add-client-submit'));
      expect(roster.sessionOf('yin-2')!.places.single.person, 'Camille Roux');
      expect(find.text('Ana · Places taken: 1 of 12'), findsOneWidget, reason: 'the options are read again');
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width: classes and appointments stand under two headings', (tester) async {
      await _pump(tester, size: size, appointments: const [_massage]);
      expect(_key('client-services-classes'), findsOneWidget);
      expect(_key('client-services-appointments'), findsOneWidget);
      await _tap(tester, _key('client-service-massage'));
      expect(_key('appointment-service-massage'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('appointments only: the booking opens at once, as before', (tester) async {
    await _pump(tester, classes: 0, appointments: const [_massage]);
    expect(_key('client-services'), findsNothing);
    expect(_key('appointment-service-massage'), findsOneWidget);
  });

  testWidgets('no service: said, with the way to make one for whoever may', (tester) async {
    await _pump(tester, classes: 0, held: const {WorkspacePermission.manageServices});
    expect(find.text('No service can be booked yet.'), findsOneWidget);
    expect(_key('client-services-new'), findsOneWidget);
  });

  testWidgets('no service, without the right to make one: said only', (tester) async {
    await _pump(tester, classes: 0);
    expect(find.text('No service can be booked yet.'), findsOneWidget);
    expect(_key('client-services-new'), findsNothing);
  });

  testWidgets('with the appointments off the roster still leads to booking a class', (tester) async {
    await _pump(
      tester,
      route: Routes.sessionRoster,
      features: {...WorkspaceFeature.values}..remove(WorkspaceFeature.sessionAppointments)..remove(WorkspaceFeature.recordingPrivacy),
    );
    await _tap(tester, _key('appointment-for-client'));
    expect(_key('client-service-Yin yoga'), findsOneWidget);
  });

  testWidgets('whoever books only their own appointments has no way there with the appointments off', (tester) async {
    await _pump(
      tester,
      route: Routes.sessionRoster,
      held: const {WorkspacePermission.viewRoster, WorkspacePermission.bookOwnAppointments},
      features: {...WorkspaceFeature.values}..remove(WorkspaceFeature.sessionAppointments)..remove(WorkspaceFeature.recordingPrivacy),
    );
    expect(_key('appointment-for-client'), findsNothing);
  });
}
