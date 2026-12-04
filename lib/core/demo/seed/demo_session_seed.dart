// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and the practitioners the Demo's reference business starts with: two rooms of two kinds and
// a retired one, and two practitioners, one of whom agreed to be shown on the public page. Nobody here is a real person.
// #3631 (studio S2) -- its class, Yoga, and the timetable that gives it twice a week within Inès's hours.
import '../../../features/money/domain/service_item.dart';
import '../../../features/sessions/domain/session_resources.dart';
import '../../../features/sessions/domain/session_timetable.dart';
import '../data/demo_money.dart';

/// The reference business's class.
const demoStudioClassId = 'demo-service-yoga';

/// The rooms of the reference business.
const demoSessionRooms = <String, List<SessionRoom>>{
  'ws-1': [
    SessionRoom(id: 'demo-room-studio', name: 'Studio Lumière', kind: 'Studio', capacity: 14),
    SessionRoom(id: 'demo-room-cabin', name: 'Cabine 2', kind: 'Cabine'),
    SessionRoom(id: 'demo-room-old', name: 'Petit salon', kind: 'Studio', capacity: 6, retired: true),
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
};

/// Adds the reference business's class to its services: Yoga, a class for twelve in the studio.
void seedDemoStudioClass(DemoMoney money) {
  if (money.services.any((s) => s.id == demoStudioClassId)) return;
  money.services.add(
    const ServiceItem(
      id: demoStudioClassId,
      workspaceId: 'ws-1',
      name: 'Yoga',
      priceCents: 1800,
      active: true,
      durationMinutes: 60,
      session: ServiceSessionFacts(
        offeredAs: ServiceOffer.klass,
        usualCapacity: 12,
        roomKind: 'Studio',
        delivery: ServiceDelivery.onSite,
      ),
    ),
  );
}

/// The reference business's timetable from the first of [today]'s month: Yoga with Inès in the studio on Tuesdays at 9:30
/// and on Thursdays at 18:30, both within her hours.
Map<String, List<TimetableEntry>> demoSessionTimetable(DateTime today) {
  final from = DateTime(today.year, today.month);
  TimetableEntry yoga(String id, int weekday, int startMinute, int minutes) => TimetableEntry(
    id: id,
    serviceId: demoStudioClassId,
    practitionerId: 'demo-practitioner-ines',
    roomId: 'demo-room-studio',
    weekday: weekday,
    startMinute: startMinute,
    durationMinutes: minutes,
    capacity: 12,
    validFrom: from,
  );
  return {
    'ws-1': [
      yoga('demo-timetable-yoga-tuesday', 2, 9 * 60 + 30, 60),
      yoga('demo-timetable-yoga-thursday', 4, 18 * 60 + 30, 75),
    ],
  };
}
