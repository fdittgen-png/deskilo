// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The practitioners and the clients of the sessions as the pages show them while the app is being filmed. A practitioner
// who is a member of the business has the invented name of the lists of members, any other one of its own; a client is
// always a member. Nothing made here is saved, printed or sent: every command names its people by id.
import '../../../core/privacy/recording_privacy.dart';
import '../domain/appointments.dart';
import '../domain/class_feed.dart';
import '../domain/client_booking.dart';
import '../domain/my_sessions.dart';
import '../domain/practitioner_engagements.dart';
import '../domain/roster_payment.dart';
import '../domain/session_analysis_lists.dart';
import '../domain/session_booking.dart';
import '../domain/session_clients.dart';
import '../domain/session_desk_customers.dart';
import '../domain/session_engagement_choice.dart';
import '../domain/session_join_requests.dart';
import '../domain/session_leaders.dart';
import '../domain/session_resources.dart';
import '../domain/session_room_reservations.dart';
import '../domain/session_roster.dart';

/// What the invented name of each practitioner of a business is made from: by the practitioner's id, and by the name for
/// a session that carries nothing else.
typedef PractitionerKeys = ({Map<String, String> byId, Map<String, String> byName});

/// No practitioner is known: each record then names its own by what it carries.
const PractitionerKeys noPractitionerKeys = (byId: {}, byName: {});

/// The keys of [practitioners], and of the [teachers] everybody may see where the list itself is not readable.
PractitionerKeys recordingPractitionerKeys(
  Iterable<SessionPractitioner> practitioners,
  Map<String, SessionTeacher> teachers,
) {
  final byId = {for (final p in practitioners) p.id: p.memberId ?? p.id};
  final byName = <String, String>{};
  for (final p in practitioners) {
    byName.putIfAbsent(_nameKey(p.displayName), () => p.memberId ?? p.id);
  }
  for (final MapEntry(key: id, value: teacher) in teachers.entries) {
    byName.putIfAbsent(_nameKey(teacher.name), () => byId[id] ?? id);
  }
  return (byId: byId, byName: byName);
}

/// [name] as two records of one person agree on it.
String _nameKey(String name) => name.trim().toLowerCase();

/// The invented name of the practitioner [name], known by [id] where the record says it; an empty name stays empty.
String _practitioner(PractitionerKeys keys, String name, {String? id}) {
  final own = id == null || id.isEmpty ? null : id;
  return recordingName(keys.byId[own] ?? keys.byName[_nameKey(name)] ?? own ?? _nameKey(name), name);
}

/// The invented name of the practitioner [name] for the records of another file, as [_practitioner] makes it here.
String recordingPractitionerName(PractitionerKeys keys, String name, {String? id}) => _practitioner(keys, name, id: id);

/// The practitioner [p] under an invented name; the public lines are free text and become a reference.
SessionPractitioner recordingPractitioner(SessionPractitioner p) => SessionPractitioner(
  id: p.id,
  displayName: recordingName(p.memberId ?? p.id, p.displayName),
  publicLines: recordingReference(p.publicLines),
  publicConsent: p.publicConsent,
  linkedToMember: p.linkedToMember,
  memberId: p.memberId,
  serviceIds: p.serviceIds,
  hours: p.hours,
  exceptions: p.exceptions,
  travelMinutes: p.travelMinutes,
  retired: p.retired,
  revision: p.revision,
);

/// The engagement [e], its supplier under the name of the supplier's own page: [supplierKeys] is supplier id → key.
PractitionerEngagement recordingEngagement(PractitionerEngagement e, Map<String, String> supplierKeys) {
  final name = e.supplierName;
  final supplier = e.supplierId ?? name ?? '';
  return PractitionerEngagement(
    id: e.id,
    practitionerId: e.practitionerId,
    kind: e.kind,
    validFrom: e.validFrom,
    validUntil: e.validUntil,
    memberId: e.memberId,
    employed: e.employed,
    supplierId: e.supplierId,
    supplierName: name == null ? null : recordingName(supplierKeys[supplier] ?? supplier, name),
    serviceIds: e.serviceIds,
  );
}

/// The session [s] waiting for its engagement, its practitioner invented.
SessionEngagementWaiting recordingEngagementWaiting(SessionEngagementWaiting s, PractitionerKeys keys) =>
    SessionEngagementWaiting(
      sessionId: s.sessionId,
      revision: s.revision,
      startsAt: s.startsAt,
      serviceName: s.serviceName,
      practitionerName: _practitioner(keys, s.practitionerName),
      engagementKind: s.engagementKind,
      choices: s.choices,
    );

/// The teachers of Classes by id, their names invented.
Map<String, SessionTeacher> recordingTeachers(Map<String, SessionTeacher> teachers, PractitionerKeys keys) => {
  for (final MapEntry(key: id, value: t) in teachers.entries)
    id: SessionTeacher(name: _practitioner(keys, t.name, id: id), agreed: t.agreed),
};

/// The service [s] with the practitioners a person picks from invented.
AppointmentService recordingAppointmentService(AppointmentService s, PractitionerKeys keys) => AppointmentService(
  id: s.id,
  name: s.name,
  durationMinutes: s.durationMinutes,
  practitioners: [
    for (final p in s.practitioners) AppointmentPractitioner(id: p.id, name: _practitioner(keys, p.name, id: p.id)),
  ],
);

/// What the desk may book a client into, the practitioners invented.
ClientBookingOptions recordingBookingOptions(ClientBookingOptions options, PractitionerKeys keys) => ClientBookingOptions(
  appointments: [for (final s in options.appointments) recordingAppointmentService(s, keys)],
  classes: [
    for (final c in options.classes)
      ClientClass(
        id: c.id,
        name: c.name,
        dates: [
          for (final d in c.dates)
            ClientClassDate(
              sessionId: d.sessionId,
              startsAt: d.startsAt,
              endsAt: d.endsAt,
              practitioner: _practitioner(keys, d.practitioner),
              capacity: d.capacity,
              taken: d.taken,
              leaders: _leaders(d.leaders, keys),
            ),
        ],
      ),
  ],
);

/// A person's own booking [s], its practitioner invented; [keys] are those of the booking's business.
MySessionItem recordingMySession(MySessionItem s, PractitionerKeys keys) => MySessionItem(
  id: s.id,
  workspaceId: s.workspaceId,
  workspaceName: s.workspaceName,
  sessionId: s.sessionId,
  serviceId: s.serviceId,
  serviceName: s.serviceName,
  practitionerName: _practitioner(keys, s.practitionerName),
  roomName: s.roomName,
  startsAt: s.startsAt,
  endsAt: s.endsAt,
  state: s.state,
  stateWire: s.stateWire,
  canCheckIn: s.canCheckIn,
  memberId: s.memberId,
  waitingPosition: s.waitingPosition,
  offeredUntil: s.offeredUntil,
  cancelDeadline: s.cancelDeadline,
  appointment: s.appointment,
  leaders: _leaders(s.leaders, keys),
);

/// Who leads a class, each under an invented name; somebody the server did not name stays without one.
List<SessionLeader> _leaders(List<SessionLeader> leaders, PractitionerKeys keys) => [
  for (final l in leaders)
    SessionLeader(l.practitionerId, role: l.role, name: _practitioner(keys, l.name, id: l.practitionerId)),
];

/// Who leads an entry of the timetable and the date read with it, their names invented; null stays null.
EntryLeaders? recordingEntryLeaders(EntryLeaders? read, PractitionerKeys keys) => read == null
    ? null
    : EntryLeaders(
        leaders: _leaders(read.leaders, keys),
        capacity: read.capacity,
        maxLeaders: read.maxLeaders,
        date: switch (read.date) {
          null => null,
          final d => DateLeaders(
            leaders: _leaders(d.leaders, keys),
            capacity: d.capacity,
            kind: d.kind,
            ownLeaders: d.ownLeaders,
            ownCapacity: d.ownCapacity,
            booked: d.booked,
          ),
        },
      );

/// A page of the class directory, its teachers invented; [keysOf] answers with the keys of a business.
ClassFeed recordingClassFeed(ClassFeed feed, PractitionerKeys Function(String workspaceId) keysOf) => ClassFeed(
  enabled: feed.enabled,
  configure: feed.configure,
  teachers: [
    for (final t in feed.teachers)
      ClassTeacherOptIn(
        id: t.id,
        workspace: t.workspace,
        name: _practitioner(keysOf(t.workspace), t.name, id: t.id),
        enabled: t.enabled,
      ),
  ],
  items: [
    for (final c in feed.items)
      ClassListing(
        id: c.id,
        workspace: c.workspace,
        service: c.service,
        name: c.name,
        teacher: switch (c.teacher) {
          final teacher? => _practitioner(keysOf(c.workspace), teacher, id: c.practitioner),
          null => null,
        },
        start: c.start,
        end: c.end,
        capacity: c.capacity,
        left: c.left,
        price: c.price,
        currency: c.currency,
        public: c.public,
        audience: c.audience,
        state: c.state,
        booking: c.booking,
        deadline: c.deadline,
        serviceId: c.serviceId,
        level: c.level,
        practitioner: c.practitioner,
        timeZone: c.timeZone,
        leaders: _leaders(c.leaders, keysOf(c.workspace)),
      ),
  ],
);

/// A room held, whoever it is for and whoever made or moved it invented, the note a reference.
RoomHold recordingRoomHold(RoomHold hold, PractitionerKeys keys) {
  final d = hold.details;
  if (d == null) return hold;
  // the server names whoever reserved without an id: a practitioner by that name is the same person
  RoomActor? actor(RoomActor? a) =>
      a == null ? null : RoomActor(name: _practitioner(keys, a.name), business: a.business);
  return RoomHold(
    roomId: hold.roomId,
    room: hold.room,
    heldFrom: hold.heldFrom,
    heldUntil: hold.heldUntil,
    mine: hold.mine,
    details: RoomHoldDetails(
      reservationId: d.reservationId,
      state: d.state,
      purpose: d.purpose,
      startsAt: d.startsAt,
      endsAt: d.endsAt,
      practitionerId: d.practitionerId,
      practitioner: _practitioner(keys, d.practitioner, id: d.practitionerId),
      note: recordingReference(d.note),
      madeBy: actor(d.madeBy),
      movedBy: actor(d.movedBy),
      hire: d.hire,
    ),
  );
}

/// A session of the roster's day, its practitioner invented.
RosterDaySession recordingRosterDay(RosterDaySession s, PractitionerKeys keys) => RosterDaySession(
  id: s.id,
  startsAt: s.startsAt,
  endsAt: s.endsAt,
  state: s.state,
  service: s.service,
  practitioner: _practitioner(keys, s.practitioner),
  capacity: s.capacity,
  booked: s.booked,
  attended: s.attended,
  room: s.room,
  leaders: _leaders(s.leaders, keys),
);

/// The roster of a session, its practitioner and everybody on it invented.
SessionRoster recordingRoster(SessionRoster r, PractitionerKeys keys) => SessionRoster(
  sessionId: r.sessionId,
  startsAt: r.startsAt,
  endsAt: r.endsAt,
  state: r.state,
  service: r.service,
  practitioner: _practitioner(keys, r.practitioner),
  capacity: r.capacity,
  room: r.room,
  closesAt: r.closesAt,
  leaders: _leaders(r.leaders, keys),
  places: [
    for (final p in r.places)
      RosterPlace(
        bookingId: p.bookingId,
        memberId: p.memberId,
        person: recordingName(p.memberId, p.person),
        state: p.state,
        checkedInAt: p.checkedInAt,
        checkedInVia: p.checkedInVia,
        payment: p.payment,
      ),
  ],
  courseOwed: [
    for (final o in r.courseOwed)
      CourseOwed(
        bookingId: o.bookingId,
        memberId: o.memberId,
        person: recordingName(o.memberId, o.person),
        payment: o.payment,
      ),
  ],
);

/// A client found by name, invented as in the lists of members.
SessionClient recordingClient(SessionClient c) =>
    SessionClient(memberId: c.memberId, name: recordingName(c.memberId, c.name), lastWithMe: c.lastWithMe);

/// The passes that end soon, their holders invented as in the lists of members.
PassesEnding recordingPassesEnding(PassesEnding read) => PassesEnding(
  maxSessions: read.maxSessions,
  maxDays: read.maxDays,
  passes: [
    for (final p in read.passes)
      PassEnding(
        entitlementId: p.entitlementId,
        memberId: p.memberId,
        name: recordingName(p.memberId, p.name),
        pass: p.pass,
        sessionsLeft: p.sessionsLeft,
        validUntil: p.validUntil,
      ),
  ],
);

/// The desk's customers, invented as in the lists of members.
DeskCustomers recordingDeskCustomers(DeskCustomers read) => DeskCustomers(
  scope: read.scope,
  complete: read.complete,
  customers: [
    for (final c in read.customers)
      DeskCustomer(
        memberId: c.memberId,
        name: recordingName(c.memberId, c.name),
        hasAccount: c.hasAccount,
        lastVisit: c.lastVisit,
        holdings: c.holdings,
        lateCancellations: c.lateCancellations,
        noShows: c.noShows,
      ),
  ],
);

/// A request to join a class, whoever asks invented; what they wrote and the answer's reason become references.
JoinRequest recordingJoinRequest(JoinRequest r) => JoinRequest(
  id: r.id,
  memberId: r.memberId,
  person: recordingName(r.memberId, r.person),
  state: r.state,
  service: r.service,
  startsAt: r.startsAt,
  sessionId: r.sessionId,
  courseSeriesId: r.courseSeriesId,
  message: switch (r.message) { final text? => recordingReference(text), null => null },
  lapsesAt: r.lapsesAt,
  sentAt: r.sentAt,
  decidedAt: r.decidedAt,
  reason: switch (r.reason) { final text? => recordingReference(text), null => null },
  outcome: r.outcome,
  mayDecide: r.mayDecide,
);

/// A booking that meets a class in the room's place, whoever booked invented under the name alone: no id comes with it.
RoomPlaceClash recordingRoomClash(RoomPlaceClash c) => RoomPlaceClash(
  reservationId: c.reservationId,
  person: recordingName(_nameKey(c.person), c.person),
  place: c.place,
  startsAt: c.startsAt,
  endsAt: c.endsAt,
  className: c.className,
  classStartsAt: c.classStartsAt,
);
