// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and the practitioners the Demo's reference business starts with: two rooms of two kinds and
// a retired one, and two practitioners, one of whom agreed to be shown on the public page. Nobody here is a real person.
// #3631 (studio S2) -- its class, Yoga, and the timetable that gives it twice a week within Inès's hours. And Studio
// Brighton's (demo_studio_seed.dart): Studio A, Dalia, and five classes a week, 52 places, with one Friday moved to the
// Saturday.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../features/sessions/domain/appointment_terms.dart';
import '../../codes/dk_code.dart';
import '../../settings/setting_defaults.g.dart';
import '../../text/collation.dart';
import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../data/demo_money.dart';
import '../data/demo_session_clients.dart' show demoDeskCustomers;
import '../data/demo_sessions.dart' show DemoSessionBooking, demoSessionRefusal;
import '../demo_clock.dart' show demoAt, demoClockAt, demoDateOf;
import '../demo_names.dart';
import '../demo_space_ids.dart';
import '../demo_space_rentals.dart' show demoStudioRates;
import 'demo_appointment_deposits.dart';
import 'demo_class_bookings.dart';
import 'demo_course_features.dart';
import 'demo_practice_sessions_seed.dart';
import 'demo_session_facts.dart';
import 'demo_space_seed.dart' show DemoSpace;
import 'demo_studio_activities.dart';
import 'demo_studio_course.dart';
import 'demo_studio_history_seed.dart';
import 'demo_studio_leaders.dart';
import 'demo_two_records_seed.dart' show demoTwiceAtDeskId, demoTwiceBoughtDaysAgo;

export 'demo_session_facts.dart'; // the booked dates, the setup evidence and whom the engagements name

/// The rooms of the reference business.
const demoSessionRooms = <String, List<SessionRoom>>{
  'ws-1': [
    // #4690 -- the class room is the studio office of the plan's second floor, as a whole (an office, never a seat)
    SessionRoom(
      id: 'demo-class-room-studio',
      name: 'Studio Lumière',
      kind: 'Studio',
      capacity: 14,
      place: (kind: 'office', id: DemoSpace.studio),
    ),
    SessionRoom(id: 'demo-room-cabin', name: 'Cabine 2', kind: 'Cabine', capacity: 8),
    SessionRoom(id: 'demo-room-old', name: 'Petit salon', kind: 'Studio', capacity: 6, retired: true),
  ],
  demoStudioSpaceId: [
    SessionRoom(id: demoStudioARoomId, name: 'Studio A', kind: 'Studio', capacity: 12),
    // #5348 -- where Emil gives his massages
    SessionRoom(id: demoTreatmentRoomId, name: 'Treatment room', kind: 'Treatment'),
    demoStudioLanguageRoom,
  ],
  demoPracticeSpaceId: demoPracticeRooms,
};

/// The practitioners of the Demo's businesses that give classes and appointments.
final demoSessionPractitioners = <String, List<SessionPractitioner>>{
  'ws-1': [
    const SessionPractitioner(
      id: 'demo-practitioner-ines',
      displayName: 'Inès Morel',
      publicLines: 'Yoga et respiration, depuis dix ans.',
      publicConsent: true,
      serviceIds: {demoStudioClassId, demoYogaFlowId, demoPilatesId, demoBarreId},
      hours: [
        (weekday: DateTime.monday, startMinute: 9 * 60, endMinute: 13 * 60),
        (weekday: DateTime.tuesday, startMinute: 9 * 60, endMinute: 14 * 60),
        // the day the Demo opens on: the class under way, and the ones after it
        (weekday: DateTime.wednesday, startMinute: 9 * 60, endMinute: 20 * 60),
        (weekday: DateTime.thursday, startMinute: 9 * 60, endMinute: 21 * 60),
        (weekday: DateTime.friday, startMinute: 9 * 60, endMinute: 13 * 60),
        (weekday: DateTime.saturday, startMinute: 9 * 60, endMinute: 14 * 60),
      ],
    ),
    const SessionPractitioner(
      id: 'demo-practitioner-tom',
      displayName: 'Tom Vidal',
      serviceIds: {demoPilatesId, demoBarreId, demoStretchingId},
      hours: [
        (weekday: DateTime.monday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.tuesday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.wednesday, startMinute: 7 * 60, endMinute: 20 * 60),
        (weekday: DateTime.thursday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.friday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.saturday, startMinute: 17 * 60, endMinute: 20 * 60),
      ],
    ),
    // #3637 -- Léa gives the massage as an appointment, Monday to Saturday from 10:00 to 17:00, and is named on the picker
    const SessionPractitioner(
      id: 'demo-practitioner-lea',
      displayName: 'Léa Garnier',
      publicConsent: true,
      serviceIds: {demoStudioMassageId},
      hours: [
        (weekday: DateTime.monday, startMinute: 10 * 60, endMinute: 17 * 60),
        (weekday: DateTime.tuesday, startMinute: 10 * 60, endMinute: 17 * 60),
        (weekday: DateTime.wednesday, startMinute: 10 * 60, endMinute: 17 * 60),
        (weekday: DateTime.thursday, startMinute: 10 * 60, endMinute: 17 * 60),
        (weekday: DateTime.friday, startMinute: 10 * 60, endMinute: 17 * 60),
        (weekday: DateTime.saturday, startMinute: 10 * 60, endMinute: 17 * 60),
      ],
    ),
  ],
  // Dalia gives both classes: in the evening on Monday, Wednesday and Friday, at noon on Tuesday and Thursday, and on
  // Saturday morning (where the moved Friday class goes); #5348 -- and private lessons on Wednesday mornings
  demoStudioSpaceId: [
    const SessionPractitioner(
      id: 'demo-studio-dalia',
      displayName: 'Dalia Okafor',
      linkedToMember: true,
      memberId: demoStudioDaliaMemberId,
      publicConsent: true, // #5348: named on the desk's appointments, a column of her own
      serviceIds: {
        demoStudioYogaFlowId, demoStudioPilatesMatId, demoBrightonPrivateLessonId, demoStudioCourseServiceId,
        demoInversionsServiceId,
      },
      hours: [
        (weekday: DateTime.monday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.wednesday, startMinute: 9 * 60, endMinute: 12 * 60),
        (weekday: DateTime.tuesday, startMinute: 12 * 60, endMinute: 14 * 60),
        (weekday: DateTime.wednesday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.thursday, startMinute: 12 * 60, endMinute: 14 * 60),
        (weekday: DateTime.friday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.saturday, startMinute: 10 * 60, endMinute: 13 * 60),
      ],
    ),
    // #4352 -- Emil teaches the mat class on Thursday evenings as an independent contractor; #5348 -- and gives
    // massages and private lessons on Wednesday mornings
    const SessionPractitioner(
      id: 'demo-studio-emil',
      displayName: 'Emil Brandt',
      // a member too, so that he reserves the Treatment room himself; his contract still names his own studio
      linkedToMember: true,
      memberId: demoStudioEmilMemberId,
      publicConsent: true,
      serviceIds: {demoStudioPilatesMatId, demoBrightonDeepTissueId, demoBrightonPrivateLessonId},
      hours: [
        (weekday: DateTime.wednesday, startMinute: 9 * 60, endMinute: 13 * 60),
        (weekday: DateTime.thursday, startMinute: 18 * 60, endMinute: 21 * 60),
      ],
    ),
    demoStudioOrganiser,
    demoStudioTutor,
  ],
  demoPracticeSpaceId: demoPracticeAdvisers,
};

/// #4352 -- Studio Brighton's engagements: Dalia an employee for the classes since January and an independent
/// contractor for the private lessons since February, Emil a contractor for everything he gives since March; nothing
/// billed.
///
/// And the reference business's: Inès and Léa are its employees, Tom an independent contractor whose own studio is one of
/// its suppliers.
final demoPractitionerEngagements = <String, List<PractitionerEngagement>>{
  demoFirstSpaceId: [
    for (final who in const ['ines', 'lea'])
      PractitionerEngagement(
        id: 'demo-engagement-$who',
        practitionerId: 'demo-practitioner-$who',
        kind: EngagementKind.employee,
        validFrom: DateTime(2026),
        employed: true,
      ),
    PractitionerEngagement(
      id: 'demo-engagement-tom',
      practitionerId: 'demo-practitioner-tom',
      kind: EngagementKind.contractor,
      validFrom: DateTime(2026),
      supplierId: demoReferenceTomSupplier.id,
      supplierName: demoReferenceTomSupplier.name,
    ),
  ],
  demoStudioSpaceId: [
    PractitionerEngagement(
      id: 'demo-studio-engagement-dalia',
      practitionerId: 'demo-studio-dalia',
      kind: EngagementKind.employee,
      validFrom: DateTime(2026),
      memberId: demoStudioDaliaMemberId,
      employed: true,
      serviceIds: const {
        demoStudioYogaFlowId, demoStudioPilatesMatId, demoStudioCourseServiceId, demoInversionsServiceId,
      },
    ),
    PractitionerEngagement(
      id: 'demo-studio-engagement-dalia-lessons',
      practitionerId: 'demo-studio-dalia',
      kind: EngagementKind.contractor,
      validFrom: DateTime(2026, 2),
      supplierId: demoStudioDaliaSupplier.id,
      supplierName: demoStudioDaliaSupplier.name,
      serviceIds: const {demoBrightonPrivateLessonId},
    ),
    PractitionerEngagement(
      id: 'demo-studio-engagement-emil',
      practitionerId: 'demo-studio-emil',
      kind: EngagementKind.contractor,
      validFrom: DateTime(2026, 3),
      supplierId: demoStudioEmilSupplier.id,
      supplierName: demoStudioEmilSupplier.name,
    ),
    demoStudioTutorEngagement(),
  ],
};

/// The days of each engagement of the member [memberId] as a practitioner of [workspaceId]: one entry without days for a
/// practitioner whose engagements are not recorded, none for a member who is no practitioner there.
List<({DateTime? since, DateTime? until})> demoEngagementDays(String workspaceId, String memberId) => [
  for (final p in demoSessionPractitioners[workspaceId] ?? const <SessionPractitioner>[])
    if (p.memberId == memberId)
      ...switch ([
        for (final e in demoPractitionerEngagements[workspaceId] ?? const <PractitionerEngagement>[])
          if (e.practitionerId == p.id) (since: e.validFrom, until: e.validUntil),
      ]) {
        [] => const [(since: null, until: null)],
        final days => days,
      },
];

/// Studio Brighton's appointments of next Wednesday as the desk leaves them (Emil's 10:00 lesson handed to Dalia), each
/// given under the engagement its practitioner holds for its service: Dalia's lessons under her contract, Emil's
/// massage under his. The list of sessions waiting for an engagement starts empty, and fills when an engagement is ended.
Map<String, List<HeldSession>> demoEngagementSessions(DateTime today) {
  final wednesday = DateTime(today.year, today.month, today.day + 1 + (DateTime.wednesday - today.weekday - 1) % 7);
  const names = {demoBrightonPrivateLessonId: 'Private lesson', demoBrightonDeepTissueId: 'Deep-tissue massage'};
  const practitioners = {'demo-studio-dalia': 'Dalia Okafor', 'demo-studio-emil': 'Emil Brandt'};
  return {
    demoStudioSpaceId: [
      for (final (id, serviceId, practitionerId, hour) in demoBrightonAppointmentsBooked)
        HeldSession(
          id: id,
          // the desk hands Emil's lesson to Dalia (#5348)
          practitionerId: id == 'brighton-emil-lesson' ? 'demo-studio-dalia' : practitionerId,
          practitionerName: practitioners[id == 'brighton-emil-lesson' ? 'demo-studio-dalia' : practitionerId]!,
          serviceId: serviceId,
          serviceName: names[serviceId]!,
          startsAt: _atBrighton(wednesday, hour),
        ),
    ],
  };
}

/// The reference business's timetable from the first of [today]'s month: Yoga with Inès in the studio on Tuesdays at 9:30
/// and on Thursdays at 18:30, both within her hours. #3636 -- and one more class on the Tuesday of [today]'s week at 11:00,
/// for that date only: the class the planner's Copy last week brings into the week after. Beside it Yoga flow in the
/// morning, Barre at noon, and Pilates with Tom in the cabin in the evening. With [now], the classes of the day the Demo
/// opens on, one of them under way, and next week's empty one are entries for their one date, as their rosters say.
Map<String, List<TimetableEntry>> demoSessionTimetable(DateTime today, {DateTime? now}) {
  final from = DateTime(today.year, today.month);
  final tuesday = DateTime(today.year, today.month, today.day - today.weekday + DateTime.tuesday);
  TimetableEntry yoga(String id, int weekday, int startMinute, int minutes, {DateTime? only}) => TimetableEntry(id: id,
      serviceId: demoStudioClassId, practitionerId: 'demo-practitioner-ines', roomId: 'demo-class-room-studio',
      weekday: weekday, startMinute: startMinute, durationMinutes: minutes, capacity: 12, validFrom: only ?? from,
      validUntil: only);
  TimetableEntry weekly(String service, int weekday, int startMinute, int places) => TimetableEntry(
      id: '${service.replaceFirst('demo-service', 'demo-timetable')}-$weekday', serviceId: service,
      practitionerId: service == demoPilatesId ? 'demo-practitioner-tom' : 'demo-practitioner-ines',
      roomId: service == demoPilatesId ? 'demo-room-cabin' : 'demo-class-room-studio',
      weekday: weekday, startMinute: startMinute, durationMinutes: 60, capacity: places, validFrom: from);
  const mon = DateTime.monday, tue = DateTime.tuesday, thu = DateTime.thursday, fri = DateTime.friday;
  const sat = DateTime.saturday;
  return {
    'ws-1': [
      for (final day in const [mon, thu, fri, sat]) weekly(demoYogaFlowId, day, 9 * 60, 12),
      for (final day in const [mon, tue, thu, fri, sat]) weekly(demoPilatesId, day, 18 * 60, 6),
      for (final day in const [tue, thu, sat]) weekly(demoBarreId, day, 12 * 60 + 30, 8),
      if (now != null)
        for (final s in demoSessionRosters(now).sessions) _onceOnly(s),
      yoga('demo-timetable-yoga-tuesday', 2, 9 * 60 + 30, 60),
      yoga('demo-timetable-yoga-thursday', 4, 18 * 60 + 30, 75),
      yoga('demo-timetable-yoga-tuesday-extra', DateTime.tuesday, 11 * 60, 60, only: tuesday),
    ],
    demoStudioSpaceId: [
      for (final day in [DateTime.monday, DateTime.wednesday, DateTime.friday])
        _studioClass(demoStudioYogaFlowId, day, (startMinute: 18 * 60, minutes: 60, places: 12), from),
      for (final day in [DateTime.tuesday, DateTime.thursday])
        _studioClass(demoStudioPilatesMatId, day, demoStudioThursdayMat, from,
            leaders: day == DateTime.thursday ? demoStudioThursdayLeaders : const []),
      // joined on request, after the Friday class moved to that morning
      _studioClass(demoInversionsServiceId, DateTime.saturday, (startMinute: 11 * 60 + 30, minutes: 60, places: 6),
          DateTime(today.year, today.month - 1)),
      demoStudioCourseEntry(today),
      demoStudioFrenchEntry(today),
    ],
    demoPracticeSpaceId: [demoPracticeQuestionsEntry(today)],
  };
}

/// The class of the roster [s] as an entry of the timetable for its one date.
TimetableEntry _onceOnly(SessionRoster s) {
  final wall = tz.TZDateTime.from(s.startsAt, workspaceLocationOf(demoReferenceZone));
  final date = DateTime(wall.year, wall.month, wall.day);
  return TimetableEntry(
    id: demoTodayEntryId(s.sessionId),
    serviceId: 'demo-service-${s.service.toLowerCase().replaceAll(' ', '-')}',
    practitionerId: demoSessionPractitioners[demoFirstSpaceId]!.firstWhere((p) => p.displayName == s.practitioner).id,
    roomId: demoSessionRooms[demoFirstSpaceId]!.firstWhere((r) => r.name == s.room).id,
    weekday: date.weekday,
    startMinute: wall.hour * Duration.minutesPerHour + wall.minute,
    durationMinutes: s.endsAt.difference(s.startsAt).inMinutes,
    capacity: s.capacity,
    validFrom: date,
    validUntil: date,
  );
}

/// A class of Studio Brighton's week, held [at] its time for its places: Dalia gives it in Studio A, alone or with
/// [leaders].
TimetableEntry _studioClass(String service, int weekday, ({int startMinute, int minutes, int places}) at, DateTime from,
        {List<SessionLeader> leaders = const []}) =>
    TimetableEntry(id: 'demo-studio-$service-$weekday', serviceId: service, practitionerId: 'demo-studio-dalia',
        roomId: 'demo-studio-room-a', weekday: weekday, startMinute: at.startMinute, durationMinutes: at.minutes,
        capacity: at.places, validFrom: from, leaders: leaders);

/// What becomes of single dates of the timetable, by entry: Studio Brighton's Friday class of next week runs Saturday 10:00;
/// and one Barre class the reference business called off.
Map<String, Map<DateTime, DateChange>> demoSessionDateChanges(DateTime today) => {
  demoClassCalledOff(today).entryId: {demoClassCalledOff(today).date: const DateCancelled()},
  'demo-studio-$demoStudioYogaFlowId-${DateTime.friday}': {
    demoStudioMovedFriday(today): DateMoved(date: demoStudioMovedSaturday(today), startMinute: 10 * 60),
  },
};
/// #3633 -- the passes and memberships the reference business sells: a pass of ten classes, a trial class, and a membership
/// of two classes a week (billed monthly), with an archived pass that is no longer sold. #4578: the pass and the trial are
/// sold at the till as their catalogue items.
/// #4819 -- built when read: the pass and the trial are named in the Demo's language.
Map<String, List<SessionProduct>> get demoSessionProducts => <String, List<SessionProduct>>{
  'ws-1': [
    SessionProduct(
      id: 'demo-product-ten',
      kind: SessionProductKind.sessionPass,
      name: DemoNames.of(DemoName.tenClassCard),
      sessions: 10,
      validityDays: 180,
      priceMinor: 12000,
      currency: 'EUR',
      catalogueItemId: demoStudioPassTenId,   // #4578 -- sold at the till as its item
    ),
    SessionProduct(
      id: 'demo-product-trial',
      kind: SessionProductKind.trial,
      name: DemoNames.of(DemoName.trialClass),
      sessions: 1,
      validityDays: 30,
      priceMinor: 1500,
      currency: 'EUR',
      catalogueItemId: demoStudioPassTrialId,
    ),
    const SessionProduct(
      id: 'demo-product-membership',
      kind: SessionProductKind.membership,
      name: 'Deux cours par semaine',
      quotaPeriod: SessionQuotaPeriod.week,
      quota: 2,
      priceMinor: 5900,
      currency: 'EUR',
    ),
    const SessionProduct(
      id: 'demo-product-five-old',
      kind: SessionProductKind.sessionPass,
      name: 'Carte 5 cours',
      sessions: 5,
      validityDays: 90,
      priceMinor: 6500,
      currency: 'EUR',
      active: false,
      revision: 2,
    ),
  ],
  // Studio Brighton's own, in its currency: what its desk sells and grants
  demoStudioSpaceId: [
    SessionProduct(
      id: 'demo-studio-product-ten',
      kind: SessionProductKind.sessionPass,
      name: DemoNames.of(DemoName.tenClassCard),
      sessions: 10,
      validityDays: 180,
      priceMinor: 12000,
      currency: 'GBP',
    ),
    SessionProduct(
      id: 'demo-studio-product-trial',
      kind: SessionProductKind.trial,
      name: DemoNames.of(DemoName.trialClass),
      sessions: 1,
      validityDays: 30,
      priceMinor: 1500,
      currency: 'GBP',
    ),
    ...demoStudioActivityPasses,
  ],
  demoPracticeSpaceId: const [demoPracticePass],
};

/// #3635 -- the rosters of the reference business on [now]'s day: a class under way whose roster holds each state once
/// (one person who checked themselves in from the app, one marked as not come, one still booked), a later class of the
/// same practitioner, one of the other practitioner that only "All" lists, and an earlier class of theirs whose
/// attendance is closed, with a no-show whose late check-in can be reported. [mine] holds the ids of the sessions of
/// the practitioner the signed-in person is. What a place owes is in [currency], that of the business shown.
({List<SessionRoster> sessions, Set<String> mine}) demoSessionRosters(DateTime now, {
  String currency = _rosterCurrency,
}) {
  // the same instant as [now], whatever the device's zone: the check-in opens and closes by it
  final minute = now.subtract(
    Duration(seconds: now.second, milliseconds: now.millisecond, microseconds: now.microsecond),
  );
  RosterPlace place(String id, String person, RosterPlaceState state, {DateTime? at, String via = 'roster'}) =>
      RosterPlace(
        bookingId: 'demo-roster-booking-$id',
        memberId: 'demo-roster-member-$id',
        person: person,
        state: state,
        checkedInAt: at,
        checkedInVia: at == null ? null : via,
        payment: _rosterPayment(id, currency),
      );
  SessionRoster session(
    String id,
    String service,
    String practitioner,
    DateTime start,
    int capacity,
    List<RosterPlace> places, {
    RosterSessionState state = RosterSessionState.scheduled,
  }) => SessionRoster(
    sessionId: 'demo-roster-session-$id',
    startsAt: start,
    endsAt: start.add(const Duration(hours: 1)),
    state: state,
    service: service,
    practitioner: practitioner,
    room: 'Studio Lumière',
    capacity: capacity,
    places: places,
  );
  final under = minute.subtract(demoRosterUnderWay);
  final today = demoDateOf(now);
  final nextWeek = demoAt(today.year, today.month, today.day + 7, 18, 30);
  return (
    sessions: [
      session('yoga', 'Yoga flow', 'Inès Morel', under, 12, [
        place('camille', 'Camille Roux', RosterPlaceState.attended,
            at: under.subtract(demoRosterArrivedEarly), via: 'me'),
        place('hugo', 'Hugo Lambert', RosterPlaceState.noShow),
        place('jade', 'Jade Perrin', RosterPlaceState.booked),
      ]),
      session('pilates', 'Pilates', 'Inès Morel', minute.add(const Duration(hours: 3)), 6, [
        place('louis', 'Louis Fabre', RosterPlaceState.booked),
        place('nina', 'Nina Garnier', RosterPlaceState.held),
      ]),
      session('barre', 'Barre', 'Tom Vidal', minute.add(const Duration(hours: 5)), 8, [
        place('emma', 'Emma Colin', RosterPlaceState.booked),
      ]),
      session('stretch', 'Stretching', 'Tom Vidal', minute.subtract(demoRosterClosedAgo), 8, [
        place('lea', 'Léa Marchand', RosterPlaceState.noShow),
        place('max', 'Max Bertin', RosterPlaceState.attended, at: minute.subtract(demoRosterClosedAgo)),
      ], state: RosterSessionState.completed),
      // next week's evening class, still empty: a client is booked into it without a check-in
      session('yoga-next-week', 'Yoga flow', 'Inès Morel', nextWeek, 12, const []),
    ],
    mine: {'demo-roster-session-yoga', 'demo-roster-session-pilates'},
  );
}

/// #3633 -- what a person of the reference business holds on [today]: the ten-class pass part used, with a week frozen
/// ahead; the membership of two classes a week, one used this week, from its monthly subscription billed to this month;
/// and a trial class used and over. #3639 -- and a five-class card the business no longer sells, bought before it
/// stopped: two classes left and its last day in four days, so its holder is told it ends soon.
SessionHoldings demoSessionHoldings(DateTime today) {
  DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);
  final month = DateTime(today.year, today.month);
  return SessionHoldings(
    entitlements: [
      HeldEntitlement(
        id: 'demo-held-five',
        kind: SessionProductKind.sessionPass,
        name: 'Carte 5 cours',
        state: HeldState.active,
        // valid 90 days, its first one 85 days ago
        validFrom: day(-85),
        validUntil: day(4),
        sessions: 5,
        sessionsLeft: 2,
        usedOn: [day(-63), day(-49), day(-35)],
      ),
      HeldEntitlement(
        id: 'demo-held-ten',
        kind: SessionProductKind.sessionPass,
        name: DemoNames.of(DemoName.tenClassCard),
        state: HeldState.active,
        validFrom: day(-30),
        validUntil: day(157),
        sessions: 10,
        sessionsLeft: 7,
        freezes: [HeldFreeze(from: day(10), to: day(16))],
        usedOn: [day(-21), day(-14), day(-7)],
      ),
      HeldEntitlement(
        id: 'demo-held-membership',
        kind: SessionProductKind.membership,
        name: 'Deux cours par semaine',
        state: HeldState.active,
        validFrom: month,
        validUntil: DateTime(today.year, today.month + 1, 0),
        quotaPeriod: SessionQuotaPeriod.week,
        quota: 2,
        usedOn: [today],
      ),
      HeldEntitlement(
        id: 'demo-held-trial',
        kind: SessionProductKind.trial,
        name: DemoNames.of(DemoName.trialClass),
        state: HeldState.active,
        validFrom: day(-75),
        validUntil: day(-45),
        sessions: 1,
        sessionsLeft: 0,
        usedOn: [day(-70)],
      ),
    ],
    subscriptions: [
      HeldSubscription(
        id: 'demo-subscription-membership',
        name: 'Deux cours par semaine',
        priceMinor: 5900,
        currency: 'EUR',
        startDate: DateTime(today.year, today.month - 2),
        state: HeldSubscriptionState.active,
        quotaPeriod: SessionQuotaPeriod.week,
        quota: 2,
        billed: {for (var i = -2; i <= 0; i++) billingMonth(DateTime(today.year, today.month + i))},
      ),
    ],
  );
}

/// The id of the use the place of [customerId] in the class [sessionId] took of what paid for it.
String demoStudioUseId(String sessionId, String customerId) => 'demo-studio-use-$sessionId-$customerId';

/// The place in the roster and in the book of [customerId] in the class [sessionId] of the studio.
String demoStudioPlaceId(String sessionId, String customerId) => '$sessionId-$customerId';

/// What the customer [memberId] of Studio Brighton holds by [history]: every pass and membership that is not over, with the
/// class each of its uses paid for, the coming ones among them, and what is left after those. One whose invoice is open
/// waits for its payment.
List<HeldEntitlement> demoStudioHeldBy(DemoStudioHistory history, String memberId) {
  final uses = _studioUsesOf(history, memberId);
  return [
    for (final sale in history.sales)
      if (sale.customerId == memberId && !sale.validUntil.isBefore(history.today))
        if (demoStudioKindOf(sale.kind) case final kind?) _studioHeld(history, sale, kind, uses[sale] ?? const []),
  ];
}

/// The classes each pass of the customer [memberId] paid for by [history], the latest first, the coming ones among them.
Map<DemoStudioSale, List<HeldUse>> _studioUsesOf(DemoStudioHistory history, String memberId) {
  final paid = [
    for (final b in history.bookings)
      if (b.used > 0) (sale: b.paidBy, held: b.held),
    for (final c in history.coming) (sale: c.paidBy, held: c.held),
  ];
  final uses = <DemoStudioSale, List<HeldUse>>{};
  for (final (:sale, :held) in paid.reversed) {
    if (sale == null || sale.customerId != memberId) continue;
    (uses[sale] ??= []).add(HeldUse(id: demoStudioUseId(held.id, memberId), day: held.day));
  }
  return uses;
}

/// What the [sale] of a [kind] is to whoever holds it, with its [uses].
HeldEntitlement _studioHeld(
  DemoStudioHistory history,
  DemoStudioSale sale,
  SessionProductKind kind,
  List<HeldUse> uses,
) {
  final products = demoSessionProducts[demoStudioSpaceId]!;
  final membership = kind == SessionProductKind.membership;
  return HeldEntitlement(
    id: 'demo-held-${sale.id}',
    kind: kind,
    // the membership is no product of the studio's list any more
    name: membership ? 'Two classes a week' : products.firstWhere((p) => p.kind == kind).name,
    state: history.invoiceOf(sale).paidOn == null ? HeldState.pending : HeldState.active,
    validFrom: sale.day,
    validUntil: sale.validUntil,
    sessions: sale.sessions,
    sessionsLeft: history.leftToBook(sale),
    quotaPeriod: membership ? SessionQuotaPeriod.week : null,
    quota: membership ? 2 : null,
    usedOn: [for (final u in uses) u.day],
    uses: uses,
  );
}

/// What somebody holds after a sale of [kind]; null for a single class, which leaves nothing to hold.
SessionProductKind? demoStudioKindOf(DemoStudioSaleKind kind) => switch (kind) {
  DemoStudioSaleKind.pass => SessionProductKind.sessionPass,
  DemoStudioSaleKind.trial => SessionProductKind.trial,
  DemoStudioSaleKind.membership => SessionProductKind.membership,
  DemoStudioSaleKind.single => null,
};

/// The ten-class card of the person who stands twice in the reference business: four classes used, one a week, six left.
HeldEntitlement _passAtDesk(DateTime today) {
  DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);
  return HeldEntitlement(
    id: 'demo-held-ten-delorme', kind: SessionProductKind.sessionPass, name: DemoNames.of(DemoName.tenClassCard),
    state: HeldState.active, validFrom: day(-demoTwiceBoughtDaysAgo), validUntil: day(179 - demoTwiceBoughtDaysAgo),
    sessions: 10, sessionsLeft: 6, uses: [
      for (var week = 1; week <= 4; week++) HeldUse(id: '${_rosterUse}delorme-$week', day: day(-7 * week)),
    ],
  );
}

/// What [memberId] holds on [today] when the Demo starts. The clients on the rosters hold what the desk's table says of
/// them and what paid their places there; the studio's other customers, those made at the desk and those of the invoices
/// ([made]) among them, hold nothing yet; everybody else holds what the Demo's person does ([demoSessionHoldings]).
List<HeldEntitlement> demoHeldBy(String memberId, DateTime today, {bool made = false}) {
  if (memberId == demoTwiceAtDeskId) return [_passAtDesk(today)];
  if (made || memberId.startsWith('brighton-customer-')) return const [];
  if (!memberId.startsWith(_rosterMember)) return demoSessionHoldings(today).entitlements;
  DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);
  // a use of today paid the place on the roster, the earlier ones a class a week each
  List<HeldUse> uses(String person, int count, {bool placed = false}) => [
    if (placed) HeldUse(id: '$_rosterUse$person', day: today),
    for (var i = placed ? 1 : 0; i < count; i++) HeldUse(id: '$_rosterUse$person-$i', day: day(-7 * (i + 1))),
  ];
  HeldEntitlement ten(String person, {required int left, required int ends, HeldState state = HeldState.active,
      bool placed = false, List<HeldFreeze> freezes = const []}) => HeldEntitlement(
    id: 'demo-held-ten-$person', kind: SessionProductKind.sessionPass, name: DemoNames.of(DemoName.tenClassCard),
    state: state, validFrom: day(ends - 179), validUntil: day(ends), sessions: 10, sessionsLeft: left,
    freezes: freezes, uses: uses(person, 10 - left, placed: placed),
  );
  return switch (memberId.substring(_rosterMember.length)) {
    'camille' => [ten('camille', left: 9, ends: 157, placed: true)],
    'hugo' => [
      HeldEntitlement(id: 'demo-held-membership-hugo', kind: SessionProductKind.membership,
          name: 'Deux cours par semaine', state: HeldState.active, validFrom: DateTime(today.year, today.month),
          validUntil: DateTime(today.year, today.month + 1, 0), quotaPeriod: SessionQuotaPeriod.week, quota: 2,
          uses: uses('hugo', 1, placed: true), usedOn: [today]),
    ],
    'louis' => [
      HeldEntitlement(id: 'demo-held-trial-louis', kind: SessionProductKind.trial,
          name: DemoNames.of(DemoName.trialClass), state: HeldState.active, validFrom: day(-10), validUntil: day(19),
          sessions: 1, sessionsLeft: 0, uses: uses('louis', 1, placed: true)),
      ten('louis', left: 10, ends: 179, state: HeldState.pending),
    ],
    'nina' => [ten('nina', left: 3, ends: 60, freezes: [HeldFreeze(from: day(-2), to: day(4))])],
    'emma' => [ten('emma', left: 5, ends: 90)],
    'max' => [ten('max', left: 4, ends: 75, placed: true)],
    _ => const [],
  };
}

/// How the ids of the people on the Demo's rosters start, and those of the uses that paid for their classes.
const _rosterMember = 'demo-roster-member-', _rosterUse = 'demo-use-';

/// The session of today's rosters each use paid for, by the use's id: what paid the places of [demoSessionRosters].
const demoRosterUses = {
  '${_rosterUse}camille': 'demo-roster-session-yoga',
  '${_rosterUse}hugo': 'demo-roster-session-yoga',
  '${_rosterUse}louis': 'demo-roster-session-pilates',
  '${_rosterUse}max': 'demo-roster-session-stretch',
};

/// A free time with the practitioner's place in the fixed order and the rooms free for it.
typedef _Free = ({FreeTime time, int rank, List<String?> rooms});
/// What an appointment of the Demo occupies: its practitioner, its room (none online) and its range, buffers included.
typedef _Held = ({String sessionId, String practitionerId, String? room, DateTime from, DateTime to, String bookingId,
    String serviceId, String memberId});

/// #3637 -- the Demo's appointments, as 1176 and 1186 keep them: a service's free times are the hours of each practitioner
/// who gives it (by name, then id) less what their appointments occupy, buffers included, on the service's step, with a
/// room of its kind free, inside the booking window; one per start for anyone. Booking one makes a session of one and
/// the booking in it, held while a deposit is paid; a time no longer free is refused with the next free times. #5348 --
/// the desk hands one to another practitioner at the same time, as 1252 does. A business starts with those [bookBefore] took.
class DemoAppointments implements AppointmentPort, AppointmentReassignPort, AppointmentTermsPort {
  DemoAppointments(this._money, this._book) {
    _book
      ..depositCollects = ((bookingId) => deposits.outcomes.collects(bookingId))
      ..cancelTermsNow = _cancelTerms;
  }

  @override
  Future<AppointmentTerms> terms(String workspaceId, {required String serviceId}) async => deposits.termsOf(
    workspaceId,
    (await demoAppointmentServices(_money, workspaceId)).firstWhere((s) => s.id == serviceId).deposit,
  );

  /// What cancelling the appointment [bookingId] does to the money, as `session_cancel_terms_v1` decides it: [late] past
  /// the free cancellation, [price] what it was agreed at.
  Future<CancelTerms> _cancelTerms(String workspaceId, String bookingId, {required bool late, required int price}) async {
    final paid = deposits.outcomes.paidAmountOf(bookingId);
    final costs = late && SettingDefaults.sessionsLateCancelCost != 'nothing';
    final treatment = await deposits.outcomes.keptTreatment(workspaceId);
    final kept = paid != null && costs && treatment.isNotEmpty && treatment != 'returned';
    return CancelTerms(
      late: late,
      currency: _money.standaloneInvoiceCommands.currency,
      depositMinor: paid,
      depositKept: kept,
      arrhes: paid != null && deposits.arrhesIn(workspaceId),
      chargedMinor: costs && !kept && price > 0 ? price : null,
    );
  }

  final DemoMoney _money;
  final DemoSessionBooking _book;
  final List<_Held> _held = [];
  final Map<String, AppointmentAnswer> _answers = {};
  /// The appointments' deposits, from the hold to their outcome; a cancelled appointment's time is given back here.
  late final deposits = DemoAppointmentDeposits(_money, _book, freed: (s) => _held.removeWhere((h) => h.sessionId == s),
      restate: (b, wire) => _book.restate(b, SessionBookingState.of(wire)));

  final Map<String, ReassignedAppointment> _reassigned = {};

  /// Whether a practitioner is away at any time between two moments: they are offered to nobody then.
  bool Function(String practitionerId, DateTime from, DateTime to) away = (_, _, _) => false;

  /// The rooms and the teachers of an activity and the rooms and the hours of an engagement; null asks nothing of them.
  SessionPlaces? places;

  /// Whether [practitionerId] may give [s] in the room called [room] on [day], under [under] or whichever engagement.
  bool _allowed(String ws, DemoAppt s, String practitionerId, String? room, DateTime day,
          {PractitionerEngagement? under}) =>
      places?.refusal(ws, serviceId: s.id, practitionerId: practitionerId, day: day, under: under,
          roomId: (demoSessionRooms[ws] ?? const <SessionRoom>[]).where((r) => r.name == room).firstOrNull?.id) == null;

  /// The members [practitionerId] has an appointment with in the business [ws].
  Future<Set<String>> clientsOf(String ws, String practitionerId) async {
    await _services(ws);
    return {for (final h in _held) if (h.practitionerId == practitionerId) h.memberId};
  }

  Future<List<DemoAppt>> _services(String ws) async {
    await deposits.follow();
    return demoAppointmentServices(_money, ws);
  }

  /// Books the [appointments] people have in the business [ws] when the Demo starts: before anybody looks, so that the
  /// first page finds them. Each has to be free then; one whose time is over is left out.
  Future<void> bookBefore(String ws, Iterable<DemoAppointmentBooked> appointments) async {
    final services = await _services(ws);
    for (final a in appointments) {
      final s = services.where((x) => x.id == a.serviceId).firstOrNull;
      final startsAt = demoClockAt(a.day, a.minute, zone: _book.zone);
      if (s == null || startsAt.isBefore(_money.clock())) continue;
      await _place(ws, a.id, s, (practitionerId: a.practitionerId, startsAt: startsAt, memberId: a.memberId));
    }
  }

  Future<DemoAppt?> _service(String ws, String id) async => (await _services(ws)).where((s) => s.id == id).firstOrNull;

  List<SessionPractitioner> _givers(String ws, String serviceId, String? practitionerId) => [
    for (final p in demoSessionPractitioners[ws] ?? const <SessionPractitioner>[])
      if (!p.retired && p.serviceIds.contains(serviceId) && (practitionerId == null || p.id == practitionerId)) p,
  ]..sort((a, b) => switch (compareNames(a.displayName, b.displayName)) { 0 => a.id.compareTo(b.id), final c => c });

  List<String?> _rooms(String ws, DemoAppt s) => s.online
      ? const [null]
      : [
          for (final r in (demoSessionRooms[ws] ?? const <SessionRoom>[]).toList()
            ..sort((a, b) => compareNames(a.name, b.name)))
            if (!r.retired && (s.roomKind.isEmpty || r.kind.trim().toLowerCase() == s.roomKind)) r.name,
        ];

  bool _clear(bool Function(_Held h) whose, DateTime from, DateTime to) =>
      !_held.any((h) => whose(h) && h.from.isBefore(to) && from.isBefore(h.to));

  /// The starts on the step inside [p]'s hours of [day] for [s], within the booking window, each with the engagement it
  /// would be given under.
  Iterable<({DateTime at, PractitionerEngagement? under})> _starts(
      String ws, SessionPractitioner p, DemoAppt s, DateTime day) sync* {
    final now = _money.clock();
    final latest = now.add(const Duration(days: SettingDefaults.sessionsBookingOpensDays));
    final worked = places?.worked(ws, p, s.id, day) ??
        [for (final h in p.hours) if (h.weekday == day.weekday) (span: h, under: null)];
    for (final (span: h, :under) in worked) {
      for (var m = h.startMinute; m + s.minutes <= h.endMinute; m += s.step) {
        final start = demoClockAt(day, m, zone: _book.zone);
        if (!start.isBefore(now) && !start.isAfter(latest)) yield (at: start, under: under);
      }
    }
  }

  /// Every free time of [s] on [day] for [practitionerId] or anyone, by start then the fixed order.
  List<_Free> _free(String ws, DemoAppt s, String? practitionerId, DateTime day) {
    final rooms = _rooms(ws, s);
    final givers = _givers(ws, s.id, practitionerId);
    final out = <_Free>[];
    for (var rank = 0; rank < givers.length; rank++) {
      final p = givers[rank];
      for (final (at: start, :under) in _starts(ws, p, s, day)) {
        final from = start.subtract(Duration(minutes: s.before));
        final to = start.add(Duration(minutes: s.minutes + s.after));
        final free = [
          for (final r in rooms)
            if (_allowed(ws, s, p.id, r, day, under: under) && (r == null || _clear((x) => x.room == r, from, to))) r,
        ];
        if (free.isEmpty || away(p.id, from, to) || !_clear((x) => x.practitionerId == p.id, from, to)) continue;
        final time = FreeTime(practitionerId: p.id, startsAt: start, endsAt: start.add(Duration(minutes: s.minutes)));
        out.add((time: time, rank: rank, rooms: free));
      }
    }
    return out
      ..sort((a, b) => switch (a.time.startsAt.compareTo(b.time.startsAt)) { 0 => a.rank - b.rank, final c => c });
  }

  static List<FreeTime> _onePerStart(Iterable<_Free> all) {
    final seen = <DateTime>{};
    return [for (final f in all) if (seen.add(f.time.startsAt)) f.time];
  }

  @override
  Future<List<AppointmentService>> services(String workspaceId) async => [
    for (final s in (await _services(workspaceId))..sort((a, b) => compareNames(a.name, b.name)))
      AppointmentService(id: s.id, name: s.name, durationMinutes: s.minutes, practitioners: [
        for (final p in _givers(workspaceId, s.id, null))
          if (p.publicConsent) AppointmentPractitioner(id: p.id, name: p.displayName),
      ]),
  ];

  @override
  Future<List<FreeTime>> freeTimes(String workspaceId,
      {required String serviceId, String? practitionerId, required DateTime day}) async {
    final s = await _service(workspaceId, serviceId);
    return s == null ? const [] : _onePerStart(_free(workspaceId, s, practitionerId, day));
  }

  @override
  Future<AppointmentAnswer> book(String workspaceId, {required String requestId, required String serviceId,
      String? practitionerId, required DateTime startsAt, required String memberId}) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final s = await _service(workspaceId, serviceId);
    if (s == null) throw _refused({'reason': SessionBookingRefusal.notBookable.wire});
    final deposit = deposits.depositFor(workspaceId, s.deposit, memberId: memberId, startsAt: startsAt);
    final (session: session, booking: booked, time: t) = await _place(workspaceId, requestId, s,
        (practitionerId: practitionerId, startsAt: startsAt, memberId: memberId));
    final held = deposit == 0 ? null : await deposits.hold(workspaceId, sessionId: session,
        bookingId: booked.bookingId, memberId: memberId, service: s.deposit, amount: deposit);
    final booking = held == null ? booked : SessionBookingAnswer(bookingId: booked.bookingId, heldUntil: held.until,
        state: SessionBookingState.held, deposit: DepositDue(invoiceId: held.invoiceId, number: held.number,
            amountMinor: held.amount, currency: held.currency));
    return _answers[requestId] = AppointmentAnswer(booking: booking, sessionId: session,
        practitionerId: t.practitionerId, startsAt: t.startsAt, endsAt: t.endsAt);
  }

  /// #3637 (1196) -- [bookingId] moved to [startsAt]: its old time given up first (given back when the new one is not
  /// free), a new session and booking, the deposit following it, held until the same moment while unpaid.
  @override
  Future<AppointmentAnswer> reschedule(String workspaceId, {required String requestId, required String bookingId,
      String? practitionerId, required DateTime startsAt}) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final given = _held.where((h) => h.bookingId == bookingId).toList();
    final s = given.isEmpty ? null : await _service(workspaceId, given.first.serviceId);
    if (s == null) throw demoSessionRefusal(DkCode.dko09, jsonEncode({'reason': 'unknown'}));
    _held.removeWhere((h) => h.bookingId == bookingId);
    final p = await _place(workspaceId, requestId, s,
        (practitionerId: practitionerId, startsAt: startsAt, memberId: given.first.memberId),
        giveBack: () => _held.addAll(given));
    _book.restate(bookingId, SessionBookingState.cancelled);
    final until = deposits.moved(bookingId, sessionId: p.session, newBookingId: p.booking.bookingId);
    final booking = until == null ? p.booking
        : SessionBookingAnswer(bookingId: p.booking.bookingId, state: SessionBookingState.held, heldUntil: until);
    return _answers[requestId] = AppointmentAnswer(booking: booking, sessionId: p.session,
        practitionerId: p.time.practitionerId, startsAt: p.time.startsAt, endsAt: p.time.endsAt);
  }

  /// #5348 -- [sessionId] handed to [practitionerId] at the same time, in [roomId] or its own room, as 1252 does: the
  /// practitioner gives the service, works then and is free then, the room is of the service's kind and free then;
  /// refused, nothing changes. The booking stays the same.
  @override
  Future<ReassignedAppointment> reassign(String workspaceId, {required String requestId, required String sessionId,
      required String practitionerId, String? roomId}) async {
    if (_reassigned[requestId] case final a?) {
      return ReassignedAppointment(practitionerId: a.practitionerId, roomId: a.roomId, replayed: true);
    }
    final h = _held.where((x) => x.sessionId == sessionId).firstOrNull;
    final s = h == null ? null : await _service(workspaceId, h.serviceId);
    final drawn = _book.sessionOf(sessionId);
    if (h == null || s == null || drawn == null || !drawn.startsAt.isAfter(_money.clock())) {
      throw _refused({'reason': SessionBookingRefusal.notMovable.wire});
    }
    final giver = _givers(workspaceId, s.id, practitionerId).firstOrNull;
    if (giver == null) throw _refused({'reason': SessionBookingRefusal.notDelivered.wire});
    final day = demoDateOf(drawn.startsAt);
    if (!_allowed(workspaceId, s, giver.id, null, day)) {
      throw _refused({'reason': SessionBookingRefusal.notDelivered.wire});
    }
    final room = roomId == null ? h.room : _roomNamed(workspaceId, s, roomId);
    if (roomId != null && room == null || !_allowed(workspaceId, s, giver.id, room, day)) {
      throw _refused({'reason': SessionBookingRefusal.noRoom.wire});
    }
    final works = _starts(workspaceId, giver, s, day).where((t) => t.at == drawn.startsAt).toList();
    if (works.isEmpty || away(giver.id, h.from, h.to) ||
        !_clear((x) => x.practitionerId == giver.id && x.sessionId != sessionId, h.from, h.to)) {
      throw _refused({'reason': SessionBookingRefusal.practitionerBusy.wire,
          'next': _next(workspaceId, s, giver.id, drawn.startsAt).take(1).toList()});
    }
    // one and the same engagement allows the hour and the room
    if (!works.any((t) => _allowed(workspaceId, s, giver.id, room, day, under: t.under)) ||
        room != h.room && !_clear((x) => x.room == room && x.sessionId != sessionId, h.from, h.to)) {
      throw _refused({'reason': SessionBookingRefusal.noRoom.wire});
    }
    _held
      ..remove(h)
      ..add((sessionId: h.sessionId, practitionerId: giver.id, room: room, from: h.from, to: h.to,
          bookingId: h.bookingId, serviceId: h.serviceId, memberId: h.memberId));
    _book.put(BookableSession(id: drawn.id, serviceName: drawn.serviceName, startsAt: drawn.startsAt,
        endsAt: drawn.endsAt, capacity: drawn.capacity, taken: drawn.taken, waiting: drawn.waiting,
        priced: drawn.priced, roomName: room ?? '', practitionerId: giver.id, serviceId: drawn.serviceId,
        appointment: true));
    return _reassigned[requestId] = ReassignedAppointment(practitionerId: giver.id,
        roomId: (demoSessionRooms[workspaceId] ?? const <SessionRoom>[]).where((r) => r.name == room).firstOrNull?.id);
  }

  /// The name of the room [roomId] when it takes [s] (of its kind, still in use); null when it does not.
  String? _roomNamed(String ws, DemoAppt s, String roomId) => _rooms(ws, s).contains(
          (demoSessionRooms[ws] ?? const <SessionRoom>[]).where((r) => r.id == roomId).firstOrNull?.name)
      ? (demoSessionRooms[ws] ?? const <SessionRoom>[]).where((r) => r.id == roomId).first.name
      : null;

  /// The session of one for [s] at [at]'s start and its member's booking in it; refused with the next free times, after
  /// [giveBack].
  Future<({String session, SessionBookingAnswer booking, FreeTime time})> _place(String ws, String requestId,
      DemoAppt s, ({String? practitionerId, DateTime startsAt, String memberId}) at,
      {void Function()? giveBack}) async {
    final (:practitionerId, :startsAt, :memberId) = at;
    final pick =
        _free(ws, s, practitionerId, demoDateOf(startsAt)).where((f) => f.time.startsAt == startsAt).firstOrNull;
    if (pick == null) {
      giveBack?.call();
      throw _refused({'reason': SessionBookingRefusal.taken.wire, 'next': _next(ws, s, practitionerId, startsAt)});
    }
    final t = pick.time;
    final session = BookableSession(id: 'demo-appointment-$requestId', serviceName: s.name, startsAt: t.startsAt,
        endsAt: t.endsAt, capacity: 1, roomName: pick.rooms.first ?? '', practitionerId: t.practitionerId,
        serviceId: s.id, appointment: true);
    _book.put(session);
    final booked = await _book.book(ws, requestId: requestId, sessionId: session.id, memberId: memberId);
    _held.add((sessionId: session.id, practitionerId: t.practitionerId, room: pick.rooms.first,
        from: t.startsAt.subtract(Duration(minutes: s.before)), to: t.endsAt.add(Duration(minutes: s.after)),
        bookingId: booked.bookingId, serviceId: s.id, memberId: memberId));
    return (session: session.id, booking: booked, time: t);
  }

  /// The next free times after [after], as a refusal names them.
  List<Map<String, String>> _next(String ws, DemoAppt s, String? practitionerId, DateTime after) => demoNextFreeTimes(
      after, (day) => [for (final f in _onePerStart(_free(ws, s, practitionerId, day)))
        (practitionerId: f.practitionerId, startsAt: f.startsAt, endsAt: f.endsAt)]);

  static AppointmentAnswer _replay(AppointmentAnswer a) => AppointmentAnswer(
      booking: DemoSessionBooking.replayed(a.booking),
      sessionId: a.sessionId, practitionerId: a.practitionerId, startsAt: a.startsAt, endsAt: a.endsAt);

  static Exception _refused(Map<String, Object> detail) => demoSessionRefusal(DkCode.dko08, jsonEncode(detail));
}

/// The desk's customers of the reference studio on the Demo's day [now]: in the desk's scope, or the people [own] names
/// for a practitioner, without a figure.
/// [made] are the clients made at the desk since, [rosters] the classes they are checked in to, [sold] what each holds, and
/// [invoiced] the customers of the invoices the business may book.
DeskCustomersPort demoDeskCustomersPort(DateTime now, {
  List<SessionClient> Function()? made,
  Iterable<SessionRoster> Function()? rosters,
  List<DeskHolding> Function(String memberId)? sold,
  Future<({Map<String, String> people, bool Function(String sessionId) teaches})?> Function(String workspaceId)? own,
  List<SessionClient> Function(String workspaceId)? invoiced,
}) => InMemoryDeskCustomers(DeskCustomers(scope: DeskCustomerScope.all, customers: demoDeskCustomers(now, ({
      required memberId, required name, lastVisit, lateCancellations, noShows,
    }) => DeskCustomer(memberId: memberId, name: name, lastVisit: lastVisit, holdings: const [],
        lateCancellations: lateCancellations, noShows: noShows))),
    made: made, rosters: rosters, sold: sold, own: own, invoiced: invoiced);

// What the classes on the Demo's rosters of today cost and what paid their places, so the desk has something to settle:
// in the class under way Camille's pass paid and Jade owes the class; the no-show is covered by a membership. In Barre
// Emma owes the class and holds a pass that would pay it. In the closed class one place is owed and one is paid.
/// The currency of the rosters where no business is named: that of the Demo's first one.
const _rosterCurrency = 'EUR';

const _yogaPrice = 1800, _pilatesPrice = 2200, _barrePrice = 2000, _inversionsPrice = 2500;

/// What a place costs in each class somebody can book, in cents, by its service: the prices the rosters below keep.
const demoClassPrices = {
  'demo-service-yoga-flow': _yogaPrice,
  'demo-service-pilates': _pilatesPrice,
  'demo-service-barre': _barrePrice,
  _inversionsService: _inversionsPrice,
};

/// The class joined on request is a workshop: no pass the Demo sells covers it, so it is the one that shows its price.
const demoClassesOutsidePasses = {_inversionsService};
const _inversionsService = 'demo-service-advanced-inversions';

/// The price of a place in each class, in cents.
const _rosterPrices = {
  'demo-roster-session-yoga': _yogaPrice,
  'demo-roster-session-pilates': _pilatesPrice,
  'demo-roster-session-barre': _barrePrice,
  'demo-roster-session-stretch': 1500,
  'demo-roster-session-yoga-next-week': _yogaPrice,
};

/// What paid the places that are paid, by the name in their ids.
const _rosterPaid = {
  'camille': PlacePaidBy(PlacePaidKind.pass, left: 9),
  'hugo': PlacePaidBy(PlacePaidKind.membership),
  'louis': PlacePaidBy(PlacePaidKind.trial, left: 0),
  'max': PlacePaidBy(PlacePaidKind.pass, left: 4),
};

/// The places nobody paid yet, each with the class it is in.
const _rosterOpen = {'jade': 'yoga', 'emma': 'barre', 'lea': 'stretch'};

/// The payment of the place of [person] on the Demo's rosters, in [currency]: paid, owed, or nothing for a place still held.
PlacePayment _rosterPayment(String person, String currency) => PlacePayment(
  currency: currency,
  paidBy: _rosterPaid[person],
  openMinor: switch (_rosterOpen[person]) {
    final session? => _rosterPrices['demo-roster-session-$session'],
    null => null,
  },
);

/// The classes left on the passes of the people on today's rosters.
const demoRosterPasses = {'demo-roster-member-camille': 9, 'demo-roster-member-emma': 5, 'demo-roster-member-max': 4};

// The rooms Studio Brighton hires out: Emil pays for the ones he uses for his own clients, 18.00 an hour for the Treatment
// room and 30.00 for Studio A. Last month he hired the Treatment room for three hours, 54.00, and the studio gave him
// Studio A for two hours a week later, 60.00; both stand on the one invoice of that month's end, 114.00, which he reads as
// its customer. What his own clients pay him is nowhere in the studio's books. The figures are fixed so that the journey
// reconciles them; the studio is registered for no VAT, so nothing is added to them.

const _emilsId = 'demo-studio-emil';
const _treatmentHired = 'demo-room-hired-treatment', _studioHired = 'demo-room-hired-studio';
const _hireInvoiceId = 'demo-studio-room-hire-invoice', demoStudioHireInvoiceNumber = 'SB-2026-0001';

/// The terms a Demo business hires its rooms out on, in its [currency] and on the clock of [zone]: the product's own
/// settings.
RoomHireRules demoHireRules(String currency, String zone) => (
  currency: currency,
  lateSharePercent: SettingDefaults.sessionsRoomHireLateShare,
  cancelHours: SettingDefaults.sessionsRoomReserveCancelHours,
  location: workspaceLocationOf(zone),
  hasService: true,
);

/// The first Saturday of last month, and the one after it, seen on the day of [now].
({DateTime first, DateTime second}) _hiredDays(DateTime now) {
  final start = DateTime(now.year, now.month - 1);
  final first = DateTime(start.year, start.month, 1 + (DateTime.saturday - start.weekday) % DateTime.daysPerWeek);
  return (first: first, second: DateTime(first.year, first.month, first.day + DateTime.daysPerWeek));
}

/// The moment the clocks of Studio Brighton show [hour] on [day].
DateTime _atBrighton(DateTime day, int hour) =>
    demoClockAt(day, hour * 60, zone: workspaceLocationOf(demoStudioZone));

/// The rooms Emil hired last month, seen on the day of [now].
List<KeptRoomReservation> demoStudioHiredRooms(DateTime now) {
  final days = _hiredDays(now);
  KeptRoomReservation hired(String id, String room, DateTime day, int from, int until, {required bool byStudio}) => (
    workspaceId: demoStudioSpaceId,
    roomId: room,
    details: RoomHoldDetails(
      reservationId: id,
      state: RoomReservationState.reserved,
      purpose: RoomPurpose.ownWork,
      startsAt: _atBrighton(day, from),
      endsAt: _atBrighton(day, until),
      practitionerId: _emilsId,
      practitioner: 'Emil Brandt',
      madeBy: RoomActor(name: byStudio ? 'Ada' : 'Emil Brandt', business: byStudio),
    ),
  );
  return [
    hired(_treatmentHired, demoTreatmentRoomId, days.first, 9, 12, byStudio: false),
    hired(_studioHired, demoStudioARoomId, days.second, 10, 12, byStudio: true),
  ];
}

/// The prices kept with the studio's reservations and what is charged for those that are over, on the day of [now]; Emil
/// and Priya are each invoiced as the member they are there, and she has hired no room yet.
RoomHireStore demoStudioHire(DateTime now) {
  final days = _hiredDays(now);
  final saturday = demoStudioMovedSaturday(DateTime(now.year, now.month, now.day));
  RoomHireTerms hourly(int units, String room, DateTime starts, {bool byStudio = false}) {
    final rate = demoStudioRates.singleWhere((r) => r.place.id == room);
    return RoomHireTerms(
      unit: rate.unit,
      mode: rate.mode,
      units: units,
      unitPriceMinor: rate.priceMinor,
      amountMinor: units * rate.priceMinor,
      currency: 'GBP',
      // what the studio set itself is cancelled free until it starts
      cancelUntil: starts.subtract(
        Duration(hours: byStudio ? 0 : SettingDefaults.sessionsRoomReserveCancelHours),
      ),
      lateSharePercent: SettingDefaults.sessionsRoomHireLateShare,
    );
  }

  final store = RoomHireStore(
    customers: {_emilsId: demoStudioEmilMemberId, demoStudioTutorId: demoStudioTutorMemberId},
  )
    ..prices.addAll({
      _treatmentHired: [hourly(3, demoTreatmentRoomId, _atBrighton(days.first, 9))],
      _studioHired: [hourly(2, demoStudioARoomId, _atBrighton(days.second, 10), byStudio: true)],
      'demo-room-reservation-emil': [hourly(3, demoTreatmentRoomId, _atBrighton(saturday, 9))],
    });
  for (final id in const [_treatmentHired, _studioHired]) {
    store.charges[id] = RoomHireCharge(
      late: false,
      amountMinor: store.prices[id]!.single.amountMinor,
      currency: 'GBP',
      invoiceId: _hireInvoiceId,
      invoiceNumber: demoStudioHireInvoiceNumber,
    );
  }
  return store;
}

/// The invoice of last month's rooms, one line for each, issued on the first of this month.
void seedStudioRoomHire(DemoMoney money, DateTime today) {
  final hire = demoStudioHire(today);
  final lines = [
    for (final (id, room) in const [(_treatmentHired, 'Treatment room'), (_studioHired, 'Studio A')])
      InvoiceLine(label: '${demoBrightonRoomHire.name}: $room', amountCents: hire.prices[id]!.single.amountMinor),
  ];
  money.invoices.add(
    Invoice(
      id: _hireInvoiceId,
      workspaceId: demoStudioSpaceId,
      memberId: demoStudioEmilMemberId,
      number: demoStudioHireInvoiceNumber,
      issuedAt: DateTime(today.year, today.month),
      title: demoBrightonRoomHire.name,
      lines: lines,
      totalCents: lines.fold(0, (sum, l) => sum + l.amountCents),
      currency: 'GBP',
      memberName: 'Emil Brandt',
      memberAddress: '',
      workspaceName: 'Studio Brighton',
      workspaceAddress: '12 Kensington Gardens, BN1 4AL Brighton',
      issuerName: 'Ada',
      signature: 'e' * 64,
      keepsOriginal: true,
    ),
  );
}
