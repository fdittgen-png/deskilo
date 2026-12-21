// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5348 -- what the desk's reassignment keeps off its form, and how it is sent: the practitioners who give the
// service (the one who has it left out), the rooms of the appointment's own kind (its own first, none online), the
// next free time a refusal names, who may reassign at all, and one request id per intent until it is answered.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/application/appointment_reassign_commands.dart';
import 'package:deskilo/features/sessions/domain/appointment_reassign.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _appointment = BookableSession(
  id: 'appt-1',
  serviceName: 'Massage',
  startsAt: DateTime.utc(2026, 12, 16, 10),
  endsAt: DateTime.utc(2026, 12, 16, 11),
  capacity: 1,
  roomName: 'Studio A',
  practitionerId: 'p-emil',
  serviceId: 'svc-massage',
  appointment: true,
);

/// Each call recorded; the first answer lost when [loseFirst], refused with [refuse] when set.
class _Port implements AppointmentReassignPort {
  _Port({this.loseFirst = false, this.refuse});

  final bool loseFirst;
  final String? refuse;
  final List<String> ids = [];

  @override
  Future<ReassignedAppointment> reassign(String workspaceId, {required String requestId, required String sessionId,
      required String practitionerId, String? roomId}) async {
    ids.add(requestId);
    if (refuse != null) throw PostgrestException(message: 'refused', code: DkCode.dko08, details: refuse);
    if (loseFirst && ids.length == 1) throw Exception('SocketException: connection reset');
    return ReassignedAppointment(practitionerId: practitionerId);
  }
}

void main() {
  test('whoever books for any practitioner may reassign; a holder of bookOwnAppointments only may not', () {
    expect(mayReassignAppointments({WorkspacePermission.manageReservations}), isTrue);
    expect(mayReassignAppointments({WorkspacePermission.manageServices}), isTrue);
    expect(mayReassignAppointments({WorkspacePermission.bookOwnAppointments}), isFalse);
    expect(mayReassignAppointments(const {}), isFalse);
  });

  test('the practitioners who give the service are offered, the one who has it left out', () {
    const services = [
      AppointmentService(id: 'svc-massage', name: 'Massage', durationMinutes: 60, practitioners: [
        AppointmentPractitioner(id: 'p-emil', name: 'Emil'),
        AppointmentPractitioner(id: 'p-dalia', name: 'Dalia'),
      ]),
      AppointmentService(id: 'svc-yoga', name: 'Yoga', durationMinutes: 60, practitioners: [
        AppointmentPractitioner(id: 'p-ines', name: 'Ines'),
      ]),
    ];
    expect(reassignCandidates(_appointment, services).map((p) => p.id), ['p-dalia']);
    expect(reassignCandidates(_appointment, const []), isEmpty);
  });

  test('the rooms of the appointment\'s own kind, its own first; none online or when its room is unknown', () {
    const rooms = [
      SessionRoom(id: 'r-b', name: 'Studio B', kind: ' studio'),
      SessionRoom(id: 'r-cabin', name: 'Cabin', kind: 'Cabine'),
      SessionRoom(id: 'r-a', name: 'Studio A', kind: 'Studio'),
      SessionRoom(id: 'r-old', name: 'Old', kind: 'Studio', retired: true),
    ];
    expect(reassignRooms(_appointment, rooms).map((r) => r.id), ['r-a', 'r-b']);
    expect(reassignRooms(_appointment, const [SessionRoom(id: 'r-b', name: 'Studio B', kind: 'Studio')]), isEmpty);
    final online = BookableSession(id: 'o', serviceName: 'Call', startsAt: _appointment.startsAt,
        endsAt: _appointment.endsAt, capacity: 1, appointment: true);
    expect(reassignRooms(online, rooms), isEmpty);
  });

  test('the next free time a refusal names, or none', () {
    expect(reassignNextFree('{"reason": "practitioner_busy", "next": [{"practitioner_id": "p", '
        '"starts_at": "2026-12-16T12:00:00+00:00", "ends_at": "2026-12-16T13:00:00+00:00"}]}'),
        DateTime.utc(2026, 12, 16, 12));
    expect(reassignNextFree('{"reason": "practitioner_busy", "next": []}'), isNull);
    expect(reassignNextFree(null), isNull);
  });

  test('a lost answer is sent again with the same request id; an answer ends the intent', () async {
    final port = _Port(loseFirst: true);
    final commands = AppointmentReassignCommands(port);
    const draft = (sessionId: 'appt-1', practitionerId: 'p-dalia', roomId: null);
    expect(await commands.send('ws-1', draft), isNotNull);
    expect(await commands.send('ws-1', draft), isNull);
    expect(port.ids, hasLength(2));
    expect(port.ids.toSet(), hasLength(1), reason: 'the same intent keeps its request id');
    expect(await commands.send('ws-1', draft), isNull);
    expect(port.ids.toSet(), hasLength(2), reason: 'sent again after its answer, it is a new request');
  });

  test('a refusal is answered and ends the intent', () async {
    final port = _Port(refuse: '{"reason": "not_delivered"}');
    final commands = AppointmentReassignCommands(port);
    const draft = (sessionId: 'appt-1', practitionerId: 'p-dalia', roomId: 'r-b');
    expect(await commands.send('ws-1', draft), isA<PostgrestException>());
    await commands.send('ws-1', draft);
    expect(port.ids.toSet(), hasLength(2));
  });
}
