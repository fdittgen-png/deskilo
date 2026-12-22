// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's rooms reserved. In Studio Brighton, on the Saturday after next Friday's moved class: Emil holds the Treatment
// room from 9:00 to 12:00 for his own clients, and Dalia holds Studio A from 14:00 to 17:00 for a workshop of the studio;
// on the Monday of that week Studio A is cleaned from 8:00 to 10:00. The Treatment room is open to the practitioners' own
// work, the other rooms are not. The other businesses start with nothing reserved. Kept in memory for the session, and
// made only once the studio is opened.
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../demo_clock.dart' show demoDateOf;
import '../demo_space_ids.dart';
import '../seed/demo_session_seed.dart';

/// The rooms of the Demo's businesses, reserved by [caller] on the clock [now]; [classes] are those already given there,
/// and [store] what was reserved before, when somebody else asks.
InMemorySessionRoomReservations demoRoomReservations({
  required RoomCaller Function(String workspaceId) caller,
  required DateTime Function() now,
  required DateTime Function(DateTime instant) wall,
  Future<List<RoomClass>> Function(String workspaceId, DateTime from, DateTime to)? classes,
  RoomReservationStore? store,
}) => InMemorySessionRoomReservations(
  rooms: (ws) async => demoSessionRooms[ws] ?? const [],
  practitioners: (ws) async => {for (final p in _practitioners(ws)) p.id: p.displayName},
  caller: caller,
  now: now,
  wall: wall,
  rules: (roomId) => RoomReserveRules(ownWork: roomId == demoTreatmentRoomId),
  classes: classes,
  store: store,
  seed: (ws) => ws == demoStudioSpaceId ? demoStudioRoomsHeld(now()) : const [],
);

/// The practitioner the member [memberId] of the Demo business [workspaceId] is; null when they give no sessions there.
String? demoPractitionerOf(String workspaceId, String? memberId) => memberId == null
    ? null
    : _practitioners(workspaceId).where((p) => p.memberId == memberId && !p.retired).firstOrNull?.id;

List<SessionPractitioner> _practitioners(String workspaceId) => demoSessionPractitioners[workspaceId] ?? const [];

/// What Studio Brighton starts with, seen on the day of [now].
List<KeptRoomReservation> demoStudioRoomsHeld(DateTime now) {
  final saturday = demoStudioMovedSaturday(demoDateOf(now));
  // the hours of the studio's own clock, in Brighton
  final location = workspaceLocationOf(demoStudioZone);
  DateTime at(int days, int hour) =>
      tz.TZDateTime(location, saturday.year, saturday.month, saturday.day + days, hour).toUtc();
  KeptRoomReservation held(
    String id,
    String roomId,
    RoomPurpose purpose,
    ({int day, int from, int until}) time, {
    ({String id, String name})? by,
    String note = '',
  }) => (
    workspaceId: demoStudioSpaceId,
    roomId: roomId,
    details: RoomHoldDetails(
      reservationId: 'demo-room-reservation-$id',
      state: RoomReservationState.reserved,
      purpose: purpose,
      startsAt: at(time.day, time.from),
      endsAt: at(time.day, time.until),
      practitionerId: by?.id,
      practitioner: by?.name ?? '',
      note: note,
    ),
  );
  const mondayBefore = DateTime.monday - DateTime.saturday;
  return [
    held('emil', demoTreatmentRoomId, RoomPurpose.ownWork, (day: 0, from: 9, until: 12),
        by: (id: 'demo-studio-emil', name: 'Emil Brandt')),
    held('dalia', demoStudioARoomId, RoomPurpose.business, (day: 0, from: 14, until: 17),
        by: (id: 'demo-studio-dalia', name: 'Dalia Okafor'), note: 'Handstand workshop'),
    held('cleaning', demoStudioARoomId, RoomPurpose.notBookable, (day: mondayBefore, from: 8, until: 10)),
  ];
}
