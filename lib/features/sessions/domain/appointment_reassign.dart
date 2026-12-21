// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk hands an appointment still to come to another practitioner, at the same time: one who gives the service,
// works then and is free then, keeping the room or taking another free one of the same kind. The server decides all of
// it in one statement (appointment_reassign_v1): the old practitioner is released only as the new one is taken, and the
// client keeps the same booking. This file only keeps a choice the server would refuse off the form, and reads what a
// refusal names.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../workspace/domain/workspace_permission.dart';
import 'appointments.dart';
import 'session_booking.dart';
import 'session_resources.dart';

/// Whether a person holding [held] may reassign an appointment: whoever books for any practitioner (managing the
/// reservations or the services). A holder of bookOwnAppointments books for their own clients with themselves only.
bool mayReassignAppointments(Set<WorkspacePermission> held) =>
    held.contains(WorkspacePermission.manageReservations) || held.contains(WorkspacePermission.manageServices);

/// The practitioners [session] may be handed to: those who give its service among [services], the one who has it now
/// left out, in the order the services name them.
List<AppointmentPractitioner> reassignCandidates(BookableSession session, List<AppointmentService> services) => [
  for (final s in services)
    if (s.id == session.serviceId)
      for (final p in s.practitioners)
        if (p.id != session.practitionerId) p,
];

/// The rooms [session] may move to: the rooms still in use of the kind its own room is, its own first. None for an
/// appointment given online, which has no room; only its own when its room is not among [rooms].
List<SessionRoom> reassignRooms(BookableSession session, List<SessionRoom> rooms) {
  if (session.roomName.isEmpty) return const [];
  final own = rooms.where((r) => r.name == session.roomName && !r.retired).firstOrNull;
  if (own == null) return const [];
  final kind = own.kind.trim().toLowerCase();
  return [
    own,
    for (final r in rooms)
      if (r.id != own.id && !r.retired && r.kind.trim().toLowerCase() == kind) r,
  ];
}

/// What the server answered to a reassignment: who gives the appointment now and in which room (null online), and
/// whether it was the answer to a request sent before.
@immutable
class ReassignedAppointment {
  const ReassignedAppointment({required this.practitionerId, this.roomId, this.replayed = false});

  factory ReassignedAppointment.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'appointment_reassign_v1');
    return ReassignedAppointment(
      practitionerId: r.string('practitioner_id'),
      roomId: r.stringOrNull('room_id'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String practitionerId;
  final String? roomId;
  final bool replayed;
}

/// The practitioner's next free time a refused reassignment names (`{"next": [{"starts_at": ...}]}`), or null when it
/// names none (nothing free over the booking window).
DateTime? reassignNextFree(String? details) {
  final next = RegExp(r'"next"\s*:\s*\[\s*\{[^}]*"starts_at"\s*:\s*"([^"]+)"').firstMatch(details ?? '')?.group(1);
  return next == null ? null : DateTime.tryParse(next);
}

/// Where a reassignment is sent: the server, or the Demo. The request id answers the same reassignment once; the same
/// id for another practitioner or room is refused.
abstract interface class AppointmentReassignPort {
  /// Hands the appointment [sessionId] to [practitionerId], in [roomId] or, null, the room it has.
  Future<ReassignedAppointment> reassign(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String practitionerId,
    String? roomId,
  });
}
