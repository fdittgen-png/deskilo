// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk reassigns an appointment (1440 wide): Emil's appointment opened beside the board is handed to Dalia, who gives
// the service, at the same time, through the panel's AppointmentReassignSheet.open. Only the practitioners who give the service are offered, the one who has it left out;
// the room is kept or another of the same kind is taken. A refusal is said in the desk's words, naming the practitioner,
// the service and the time, with the next free time; nothing is sent twice for one intent. A practitioner who books for
// their own clients only is offered no reassignment.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_client_booking.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/appointment_reassign.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/providers/client_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart' show sessionRoomsProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/board_finders.dart';
import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';

const _desk = Size(1440, 900);

/// Tomorrow's appointment of Emil, at 10:00 UTC in Studio A.
final _tomorrow = kTestNow.toUtc().add(const Duration(days: 1));
final _appointment = BookableSession(
  id: 'appt-1',
  serviceName: 'Massage',
  startsAt: DateTime.utc(_tomorrow.year, _tomorrow.month, _tomorrow.day, 10),
  endsAt: DateTime.utc(_tomorrow.year, _tomorrow.month, _tomorrow.day, 11),
  capacity: 1,
  taken: 1,
  roomName: 'Studio A',
  practitionerId: 'p-emil',
  serviceId: 'svc-massage',
  appointment: true,
);

/// Studio A and Studio B take the massage; the cabin is of another kind, the old studio retired.
const _rooms = [
  SessionRoom(id: 'r-a', name: 'Studio A', kind: 'Studio'),
  SessionRoom(id: 'r-b', name: 'Studio B', kind: 'studio '),
  SessionRoom(id: 'r-cabin', name: 'Cabin', kind: 'Cabine'),
  SessionRoom(id: 'r-old', name: 'Old studio', kind: 'Studio', retired: true),
];

/// The massage, given by Emil and Dalia; Yoga, by Ines.
class _Clients implements SessionClientsPort {
  @override
  Future<List<AppointmentService>> options(String workspaceId) async => const [
    AppointmentService(
      id: 'svc-massage',
      name: 'Massage',
      durationMinutes: 60,
      practitioners: [
        AppointmentPractitioner(id: 'p-emil', name: 'Emil Brandt'),
        AppointmentPractitioner(id: 'p-dalia', name: 'Dalia Rossi'),
      ],
    ),
    AppointmentService(
      id: 'svc-yoga',
      name: 'Yoga',
      durationMinutes: 60,
      practitioners: [AppointmentPractitioner(id: 'p-ines', name: 'Ines Morel')],
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The reasons about whom an appointment goes to or its room, which the server names bare.
const _atAField = {'practitioner_activity', 'room_activity', 'room_engagement'};

/// The reassignments asked; each answer taken in turn from [refusals] (a reason, with the next free time for
/// practitioner_busy), then done.
class _Reassign implements AppointmentReassignPort {
  _Reassign([this.refusals = const []]);

  final List<String> refusals;
  final List<({String requestId, String sessionId, String practitionerId, String? roomId})> asked = [];

  @override
  Future<ReassignedAppointment> reassign(String workspaceId, {required String requestId, required String sessionId,
      required String practitionerId, String? roomId}) async {
    asked.add((requestId: requestId, sessionId: sessionId, practitionerId: practitionerId, roomId: roomId));
    if (asked.length <= refusals.length) {
      final reason = refusals[asked.length - 1];
      if (_atAField.contains(reason)) throw PostgrestException(message: 'refused', code: DkCode.dko02, details: reason);
      final next = _appointment.startsAt.add(const Duration(hours: 2)).toIso8601String();
      throw PostgrestException(
        message: 'refused',
        code: DkCode.dko08,
        details: reason == 'practitioner_busy'
            ? '{"reason": "practitioner_busy", "next": [{"practitioner_id": "$practitionerId", "starts_at": "$next", '
                  '"ends_at": "$next"}]}'
            : '{"reason": "$reason"}',
      );
    }
    return ReassignedAppointment(practitionerId: practitionerId, roomId: roomId);
  }
}

Future<void> _pump(WidgetTester tester, _Reassign port, {Set<WorkspacePermission>? held}) async {
  tester.view.physicalSize = _desk;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final book = classBook(() => kTestNow)..put(_appointment);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionBooking: book),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        myPermissionsProvider.overrideWithValue(held ?? {WorkspacePermission.manageReservations}),
        sessionClientsPortProvider.overrideWithValue(_Clients()),
        // no classes: the page is the appointments' board
        clientBookingPortProvider.overrideWithValue(
          InMemoryClientBooking(
            InMemorySessionRoster(sessions: const [], mine: const {}, now: () => kTestNow),
            appointments: _Clients().options,
          ),
        ),
        appointmentReassignPortProvider.overrideWithValue(port),
        sessionRoomsProvider.overrideWith((ref, workspaceId) async => _rooms),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionAppointmentForClient));
  await tester.pumpAndSettle();
  await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Next'));
  await tester.pumpAndSettle();
  await _tap(tester, boardItem('appt-1'));
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Dalia is offered, Emil is not; the room kept or another studio, never the cabin', (tester) async {
    await _pump(tester, _Reassign());
    expect(tester.takeException(), isNull);
    await _tap(tester, _key('appointment-desk-reassign'));
    expect(find.textContaining('Massage on'), findsOneWidget);
    await _tap(tester, _key('appointment-reassign-practitioner'));
    expect(_key('appointment-reassign-practitioner-p-dalia'), findsWidgets);
    expect(_key('appointment-reassign-practitioner-p-emil'), findsNothing);
    expect(_key('appointment-reassign-practitioner-p-ines'), findsNothing, reason: 'Ines gives no massage');
    await _tap(tester, _key('appointment-reassign-practitioner-p-dalia').last);
    await _tap(tester, _key('appointment-reassign-room'));
    expect(find.text('Keep Studio A'), findsWidgets);
    expect(_key('appointment-reassign-room-r-b'), findsWidgets);
    expect(_key('appointment-reassign-room-r-cabin'), findsNothing);
    expect(_key('appointment-reassign-room-r-old'), findsNothing);
  });

  testWidgets('handed to Dalia, the room kept: the server is told whom, the panel closes', (tester) async {
    final port = _Reassign();
    await _pump(tester, port);
    await _tap(tester, _key('appointment-desk-reassign'));
    await _tap(tester, _key('appointment-reassign-submit'));
    expect(port.asked.single.sessionId, 'appt-1');
    expect(port.asked.single.practitionerId, 'p-dalia');
    expect(port.asked.single.roomId, isNull, reason: 'none named keeps the room the appointment has');
    expect(find.text('Massage is now with Dalia Rossi.'), findsOneWidget);
    expect(_key('appointment-desk-panel'), findsNothing);
  });

  testWidgets('another studio taken: the server is told which', (tester) async {
    final port = _Reassign();
    await _pump(tester, port);
    await _tap(tester, _key('appointment-desk-reassign'));
    await _tap(tester, _key('appointment-reassign-room'));
    await _tap(tester, _key('appointment-reassign-room-r-b').last);
    await _tap(tester, _key('appointment-reassign-submit'));
    expect(port.asked.single.roomId, 'r-b');
  });

  testWidgets('refused: each refusal in the desk\'s words, then done with a new request', (tester) async {
    final port = _Reassign(['not_delivered', 'practitioner_busy', 'no_room']);
    await _pump(tester, port);
    await _tap(tester, _key('appointment-desk-reassign'));
    await _tap(tester, _key('appointment-reassign-submit'));
    expect(find.text('Dalia Rossi does not give Massage'), findsOneWidget);
    await _tap(tester, _key('appointment-reassign-submit'));
    expect(find.textContaining('Dalia Rossi is not free at'), findsOneWidget);
    expect(find.textContaining('next free:'), findsOneWidget);
    await _tap(tester, _key('appointment-reassign-submit'));
    expect(find.textContaining('No studio room is free at'), findsOneWidget);
    await _tap(tester, _key('appointment-reassign-submit'));
    expect(find.text('Massage is now with Dalia Rossi.'), findsOneWidget);
    expect(port.asked.map((a) => a.requestId).toSet(), hasLength(4), reason: 'a refusal ends the intent');
  });

  testWidgets('refused for the activity or the engagement: said at the practitioner, or at the room', (tester) async {
    final port = _Reassign(['practitioner_activity', 'room_activity', 'room_engagement']);
    await _pump(tester, port);
    await _tap(tester, _key('appointment-desk-reassign'));
    for (final (field, words) in const [
      ('appointment-reassign-practitioner', 'This practitioner does not teach in this activity.'),
      ('appointment-reassign-room', 'This room is not one of the rooms of this activity.'),
      ('appointment-reassign-room', 'This practitioner’s engagement is not for this room.'),
    ]) {
      await _tap(tester, _key('appointment-reassign-submit'));
      expect(find.descendant(of: _key(field), matching: find.text(words)), findsOneWidget);
      expect(_key('form-sheet-error'), findsNothing);
    }
    await _tap(tester, _key('appointment-reassign-submit'));
    expect(find.text('Massage is now with Dalia Rossi.'), findsOneWidget);
  });

  testWidgets('a practitioner booking for their own clients only is offered no reassignment', (tester) async {
    await _pump(tester, _Reassign(), held: {WorkspacePermission.bookOwnAppointments});
    expect(_key('appointment-desk-detail-appt-1'), findsOneWidget);
    expect(_key('appointment-desk-reassign'), findsNothing);
  });
}
