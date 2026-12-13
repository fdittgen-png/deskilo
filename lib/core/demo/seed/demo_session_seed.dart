// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and the practitioners the Demo's reference business starts with: two rooms of two kinds and
// a retired one, and two practitioners, one of whom agreed to be shown on the public page. Nobody here is a real person.
// #3631 (studio S2) -- its class, Yoga, and the timetable that gives it twice a week within Inès's hours. And Studio
// Brighton's (demo_studio_seed.dart): Studio A, Dalia, and five classes a week, 52 places, with one Friday moved to the
// Saturday.
// #4352 -- and how its practitioners work for it: Dalia is an employee (the member she is), Emil an independent contractor
// (the supplier his own studio is).
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;

import '../../../features/sessions/providers/session_providers.dart';
import '../data/demo_money.dart';
import '../demo_space_ids.dart';
import 'demo_space_seed.dart' show DemoSpace;

/// The Demo roster's class started this long ago; its first person arrived this much before it.
const _rosterUnderWay = Duration(minutes: 30);
const _rosterArrivedEarly = Duration(minutes: 5);

/// The rooms of the reference business.
const demoSessionRooms = <String, List<SessionRoom>>{
  'ws-1': [
    // #4690 -- the class room is the studio office of the plan's second floor, as a whole (an office, never a seat)
    SessionRoom(
      id: 'demo-room-studio',
      name: 'Studio Lumière',
      kind: 'Studio',
      capacity: 14,
      place: (kind: 'office', id: DemoSpace.studio),
    ),
    SessionRoom(id: 'demo-room-cabin', name: 'Cabine 2', kind: 'Cabine'),
    SessionRoom(id: 'demo-room-old', name: 'Petit salon', kind: 'Studio', capacity: 6, retired: true),
  ],
  demoStudioSpaceId: [
    SessionRoom(id: 'demo-studio-room-a', name: 'Studio A', kind: 'Studio', capacity: 12),
  ],
};

/// The practitioners of the reference business.
const demoSessionPractitioners = <String, List<SessionPractitioner>>{
  'ws-1': [
    SessionPractitioner(
      id: 'demo-practitioner-ines',
      displayName: 'Inès Morel',
      publicLines: 'Yoga et respiration, depuis dix ans.',
      publicConsent: true,
      serviceIds: {demoStudioClassId},
      hours: [
        (weekday: 2, startMinute: 9 * 60, endMinute: 13 * 60),
        (weekday: 4, startMinute: 17 * 60, endMinute: 21 * 60),
      ],
    ),
    SessionPractitioner(id: 'demo-practitioner-tom', displayName: 'Tom Vidal'),
  ],
  // Dalia gives both classes: in the evening on Monday, Wednesday and Friday, at noon on Tuesday and Thursday, and on
  // Saturday morning (where the moved Friday class goes)
  demoStudioSpaceId: [
    SessionPractitioner(
      id: 'demo-studio-dalia',
      displayName: 'Dalia Okafor',
      serviceIds: {demoStudioYogaFlowId, demoStudioPilatesMatId},
      hours: [
        (weekday: DateTime.monday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.tuesday, startMinute: 12 * 60, endMinute: 14 * 60),
        (weekday: DateTime.wednesday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.thursday, startMinute: 12 * 60, endMinute: 14 * 60),
        (weekday: DateTime.friday, startMinute: 17 * 60, endMinute: 20 * 60),
        (weekday: DateTime.saturday, startMinute: 10 * 60, endMinute: 13 * 60),
      ],
    ),
    // #4352 -- Emil teaches the mat class on Thursday evenings as an independent contractor
    SessionPractitioner(
      id: 'demo-studio-emil',
      displayName: 'Emil Brandt',
      serviceIds: {demoStudioPilatesMatId},
      hours: [(weekday: DateTime.thursday, startMinute: 18 * 60, endMinute: 21 * 60)],
    ),
  ],
};

/// #4352 -- the member Dalia is in Studio Brighton, whom her engagement as an employee names.
const demoStudioDaliaMemberId = 'brighton-teacher-dalia';

/// #4352 -- the supplier Emil's own studio is, whom his engagement as an independent contractor names.
const demoStudioEmilSupplier = Supplier(
  id: 'demo-studio-supplier-emil',
  number: '1',
  name: 'Emil Brandt Pilates',
  contact: 'Emil Brandt',
  city: 'Hove',
);

/// #4352 -- how Studio Brighton's practitioners work for it: Dalia an employee since January, Emil an independent contractor
/// since March. Nothing here bills or pays anyone.
final demoPractitionerEngagements = <String, List<PractitionerEngagement>>{
  demoStudioSpaceId: [
    PractitionerEngagement(
      id: 'demo-studio-engagement-dalia',
      practitionerId: 'demo-studio-dalia',
      kind: EngagementKind.employee,
      validFrom: DateTime(2026),
      memberId: demoStudioDaliaMemberId,
      employed: true,
    ),
    PractitionerEngagement(
      id: 'demo-studio-engagement-emil',
      practitionerId: 'demo-studio-emil',
      kind: EngagementKind.contractor,
      validFrom: DateTime(2026, 3),
      supplierId: demoStudioEmilSupplier.id,
      supplierName: demoStudioEmilSupplier.name,
    ),
  ],
};

/// The reference business's timetable from the first of [today]'s month: Yoga with Inès in the studio on Tuesdays at 9:30
/// and on Thursdays at 18:30, both within her hours. #3636 -- and one more class on the Tuesday of [today]'s week at 11:00,
/// for that date only: the class the planner's Copy last week brings into the week after.
Map<String, List<TimetableEntry>> demoSessionTimetable(DateTime today) {
  final from = DateTime(today.year, today.month);
  final tuesday = DateTime(today.year, today.month, today.day - today.weekday + DateTime.tuesday);
  TimetableEntry yoga(String id, int weekday, int startMinute, int minutes, {DateTime? only}) => TimetableEntry(
    id: id,
    serviceId: demoStudioClassId,
    practitionerId: 'demo-practitioner-ines',
    roomId: 'demo-room-studio',
    weekday: weekday,
    startMinute: startMinute,
    durationMinutes: minutes,
    capacity: 12,
    validFrom: only ?? from,
    validUntil: only,
  );
  return {
    'ws-1': [
      yoga('demo-timetable-yoga-tuesday', 2, 9 * 60 + 30, 60),
      yoga('demo-timetable-yoga-thursday', 4, 18 * 60 + 30, 75),
      yoga('demo-timetable-yoga-tuesday-extra', DateTime.tuesday, 11 * 60, 60, only: tuesday),
    ],
    demoStudioSpaceId: [
      for (final day in [DateTime.monday, DateTime.wednesday, DateTime.friday])
        _studioClass(demoStudioYogaFlowId, day, 18 * 60, 60, 12, from),
      for (final day in [DateTime.tuesday, DateTime.thursday])
        _studioClass(demoStudioPilatesMatId, day, 12 * 60 + 30, 45, 8, from),
    ],
  };
}

/// A class of Studio Brighton's week: Dalia gives it in Studio A.
TimetableEntry _studioClass(String service, int weekday, int startMinute, int minutes, int places, DateTime from) =>
    TimetableEntry(
      id: 'demo-studio-$service-$weekday',
      serviceId: service,
      practitionerId: 'demo-studio-dalia',
      roomId: 'demo-studio-room-a',
      weekday: weekday,
      startMinute: startMinute,
      durationMinutes: minutes,
      capacity: places,
      validFrom: from,
    );

/// The Friday of the week after [today]'s, whose Yoga Flow class Studio Brighton moves to the Saturday morning.
DateTime _studioMovedFriday(DateTime today) =>
    DateTime(today.year, today.month, today.day - today.weekday + DateTime.friday + DateTime.daysPerWeek);

/// What becomes of single dates of the Demo's timetable, by entry: Studio Brighton's Friday class of next week runs on the
/// Saturday at 10:00.
Map<String, Map<DateTime, DateChange>> demoSessionDateChanges(DateTime today) {
  final friday = _studioMovedFriday(today);
  return {
    'demo-studio-$demoStudioYogaFlowId-${DateTime.friday}': {
      friday: DateMoved(date: DateTime(friday.year, friday.month, friday.day + 1), startMinute: 10 * 60),
    },
  };
}
/// #3636 -- the dates of the Demo's timetable somebody booked: next week's Thursday class. A published change to that
/// class keeps that date as it was, and the planner names it after Publish (1131).
Map<String, Set<DateTime>> demoSessionBooked(DateTime today) => {
  'demo-timetable-yoga-thursday': {
    DateTime(today.year, today.month, today.day - today.weekday + DateTime.thursday + DateTime.daysPerWeek),
  },
};

/// #3633 -- the passes and memberships the reference business sells: a pass of ten classes, a trial class, and a membership
/// of two classes a week (billed monthly), with an archived pass that is no longer sold. #4578: the pass and the trial are
/// sold at the till as their catalogue items.
const demoSessionProducts = <String, List<SessionProduct>>{
  'ws-1': [
    SessionProduct(
      id: 'demo-product-ten',
      kind: SessionProductKind.sessionPass,
      name: 'Carte 10 cours',
      sessions: 10,
      validityDays: 180,
      priceMinor: 12000,
      currency: 'EUR',
      catalogueItemId: demoStudioPassTenId,   // #4578 -- sold at the till as its item
    ),
    SessionProduct(
      id: 'demo-product-trial',
      kind: SessionProductKind.trial,
      name: "Cours d'essai",
      sessions: 1,
      validityDays: 30,
      priceMinor: 1500,
      currency: 'EUR',
      catalogueItemId: demoStudioPassTrialId,
    ),
    SessionProduct(
      id: 'demo-product-membership',
      kind: SessionProductKind.membership,
      name: 'Deux cours par semaine',
      quotaPeriod: SessionQuotaPeriod.week,
      quota: 2,
      priceMinor: 5900,
      currency: 'EUR',
    ),
    SessionProduct(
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
};

/// #3641 -- what the Demo business [workspaceId] has set up of its sessions, as `workspace_setup_status` reads it:
/// who gives them with their hours, a room, the weekly timetable and the passes it sells.
Map<String, bool> demoSessionSetupEvidence(String workspaceId, DateTime today) => {
  'session_practitioners': (demoSessionPractitioners[workspaceId] ?? const []).any(
    (p) => !p.retired && p.hours.isNotEmpty,
  ),
  'session_rooms': (demoSessionRooms[workspaceId] ?? const []).any((r) => !r.retired),
  // #4690 a class room that is a place of the floor plan: Studio Lumière is the Studio office
  'shared_room': (demoSessionRooms[workspaceId] ?? const []).any((r) => !r.retired && r.place != null),
  'session_timetable': (demoSessionTimetable(today)[workspaceId] ?? const []).any((e) => !e.retired),
  'session_passes': (demoSessionProducts[workspaceId] ?? const []).any((p) => p.active),
};

/// #3635 -- the rosters of the reference business on [now]'s day: a class under way whose roster holds each state once
/// (one person checked in, one marked as not come, one still booked), a later class of the same practitioner, and one
/// of the other practitioner that only "All" lists. [mine] holds the ids of the sessions of the practitioner the signed-in
/// person is.
({List<SessionRoster> sessions, Set<String> mine}) demoSessionRosters(DateTime now) {
  final minute = DateTime(now.year, now.month, now.day, now.hour, now.minute);
  RosterPlace place(String id, String person, RosterPlaceState state, {DateTime? at}) => RosterPlace(
    bookingId: 'demo-roster-booking-$id',
    memberId: 'demo-roster-member-$id',
    person: person,
    state: state,
    checkedInAt: at,
    checkedInVia: at == null ? null : 'roster',
  );
  SessionRoster session(
    String id,
    String service,
    String practitioner,
    DateTime start,
    int capacity,
    List<RosterPlace> places,
  ) => SessionRoster(
    sessionId: 'demo-roster-session-$id',
    startsAt: start,
    endsAt: start.add(const Duration(hours: 1)),
    state: RosterSessionState.scheduled,
    service: service,
    practitioner: practitioner,
    room: 'Studio Lumière',
    capacity: capacity,
    places: places,
  );
  final under = minute.subtract(_rosterUnderWay);
  return (
    sessions: [
      session('yoga', 'Yoga flow', 'Inès Morel', under, 12, [
        place('camille', 'Camille Roux', RosterPlaceState.attended, at: under.subtract(_rosterArrivedEarly)),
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
    ],
    mine: {'demo-roster-session-yoga', 'demo-roster-session-pilates'},
  );
}

/// #3633 -- what a person of the reference business holds on [today]: the ten-class pass part used, with a week frozen
/// ahead; the membership of two classes a week, one used this week, from its monthly subscription billed to this month;
/// and a trial class used and over.
SessionHoldings demoSessionHoldings(DateTime today) {
  DateTime day(int offset) => DateTime(today.year, today.month, today.day + offset);
  final month = DateTime(today.year, today.month);
  return SessionHoldings(
    entitlements: [
      HeldEntitlement(
        id: 'demo-held-ten',
        kind: SessionProductKind.sessionPass,
        name: 'Carte 10 cours',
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
        name: "Cours d'essai",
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
