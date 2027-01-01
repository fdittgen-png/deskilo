// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's practice gives by appointment: three services of its catalogue, its two advisers with their hours, two
// consulting rooms, a day full of appointments on the day the Demo opens on and a few on the working days after it. One
// evening a week everybody may ask their questions together: the class its timetable holds. The clients are the
// practice's own invented ones.
import '../../time/calendar_days.dart';
import '../data/demo_money.dart' show DemoMoney;
import '../demo_clock.dart' show demoDateOf;
import '../demo_persona.dart';
import '../demo_space_ids.dart';
import 'demo_course_features.dart';
import 'demo_offer_domain.dart';

/// The services given by appointment, by the ids of the practice's catalogue, and the evening of questions beside them.
const _consultation = 'practice-service-0',
    _phoneAdvice = 'practice-service-4',
    _followUp = 'practice-service-6';
const _questions = 'practice-service-questions';

const _roomKind = 'Consulting';

/// The two rooms the practice advises in.
const demoPracticeRooms = [
  SessionRoom(
    id: 'practice-room-1',
    name: 'Consulting room 1',
    kind: _roomKind,
    capacity: 8,
  ),
  SessionRoom(
    id: 'practice-room-2',
    name: 'Consulting room 2',
    kind: _roomKind,
    capacity: 4,
  ),
];

/// Both advisers are there on every working day, with an hour's break at noon.
final List<WeeklyHours> _hours = [
  for (final day in [
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
  ]) ...[
    (weekday: day, startMinute: 9 * 60, endMinute: 12 * 60 + 30),
    (weekday: day, startMinute: 13 * 60 + 30, endMinute: 19 * 60),
  ],
];

const _owner = 'practice-adviser-owner', _adviser = 'practice-adviser-second';

/// The two who advise: the practice's owner and its administrator.
final demoPracticeAdvisers = [
  for (final (id, person, line) in [
    (
      _owner,
      DemoPersona.owner.person,
      'Advises founders on their first years.',
    ),
    (
      _adviser,
      DemoPersona.admin.person,
      'Contracts, opinions and what follows from them.',
    ),
  ])
    SessionPractitioner(
      id: id,
      displayName: person.name,
      publicLines: line,
      linkedToMember: true,
      memberId: person.memberId,
      publicConsent: true,
      serviceIds: {
        _consultation,
        _phoneAdvice,
        _followUp,
        if (id == _owner) _questions,
      },
      hours: _hours,
    ),
];

/// How a service of the practice's catalogue is given: its length in minutes and what a visitor books.
const _byAppointment = <String, ({int minutes, ServiceSessionFacts session})>{
  _consultation: (
    minutes: 60,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.appointment,
      usualCapacity: 1,
      roomKind: _roomKind,
      delivery: ServiceDelivery.onSite,
      appointment: AppointmentTimes(step: 30),
    ),
  ),
  _phoneAdvice: (
    minutes: 15,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.appointment,
      usualCapacity: 1,
      delivery: ServiceDelivery.online,
      appointment: AppointmentTimes(step: 15),
    ),
  ),
  _followUp: (
    minutes: 30,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.appointment,
      usualCapacity: 1,
      roomKind: _roomKind,
      delivery: ServiceDelivery.onSite,
      appointment: AppointmentTimes(step: 30),
    ),
  ),
};

/// Offers those services of [money]'s catalogue by appointment, and adds the evening of questions to it. Their names,
/// prices and tax stay those of the practice's own invoices.
void seedPracticeSessionServices(DemoMoney money) {
  money.services.setAll(0, [
    for (final service in money.services)
      if (_byAppointment[service.id] case (:final minutes, :final session)?)
        service.copyWith(durationMinutes: minutes, session: session)
      else
        service,
  ]);
  money.services.add(
    const ServiceItem(
      id: _questions,
      workspaceId: demoPracticeSpaceId,
      name: 'Question hour for founders',
      priceCents: 2000,
      active: true,
      durationMinutes: 60,
      session: ServiceSessionFacts(
        offeredAs: ServiceOffer.klass,
        usualCapacity: 8,
        roomKind: _roomKind,
        delivery: ServiceDelivery.onSite,
      ),
    ),
  );
}

/// The practice's one class of the week, on Tuesday evenings, from the first of [today]'s month.
TimetableEntry demoPracticeQuestionsEntry(DateTime today) => TimetableEntry(
  id: 'practice-timetable-questions',
  serviceId: _questions,
  practitionerId: _owner,
  roomId: demoPracticeRooms.first.id,
  weekday: DateTime.tuesday,
  startMinute: 18 * 60,
  durationMinutes: 60,
  capacity: 8,
  validFrom: DateTime(today.year, today.month),
);

/// What a client may buy to pay for five evenings at once.
const demoPracticePass = SessionProduct(
  id: 'practice-product-questions-five',
  kind: SessionProductKind.sessionPass,
  name: 'Five question hours',
  sessions: 5,
  validityDays: 365,
  priceMinor: 9000,
  currency: 'EUR',
);

/// An appointment somebody has when the Demo starts: on [day], at [minute] minutes after midnight on the clocks of the
/// business.
typedef DemoAppointmentBooked = ({
  String id,
  String serviceId,
  String practitionerId,
  DateTime day,
  int minute,
  String memberId,
});

/// The appointments: how many working days ahead, when, what, with whom and for which client of the practice. None the
/// working day after the Demo's own, which is a public holiday.
const _booked = [
  (days: 0, at: 10 * 60, service: _consultation, by: _owner, client: 1),
  (days: 0, at: 11 * 60, service: _followUp, by: _owner, client: 2),
  (days: 0, at: 11 * 60 + 30, service: _phoneAdvice, by: _owner, client: 3),
  (days: 0, at: 13 * 60 + 30, service: _consultation, by: _owner, client: 4),
  (days: 0, at: 15 * 60, service: _consultation, by: _owner, client: 5),
  (days: 0, at: 14 * 60, service: _followUp, by: _adviser, client: 1),
  (days: 0, at: 14 * 60 + 30, service: _phoneAdvice, by: _adviser, client: 2),
  (days: 0, at: 16 * 60, service: _consultation, by: _adviser, client: 3),
  (days: 2, at: 10 * 60, service: _consultation, by: _owner, client: 3),
  (days: 2, at: 11 * 60, service: _followUp, by: _adviser, client: 5),
  (days: 3, at: 9 * 60, service: _consultation, by: _owner, client: 2),
  (days: 3, at: 10 * 60, service: _consultation, by: _adviser, client: 1),
  (days: 4, at: 14 * 60, service: _followUp, by: _owner, client: 4),
];

/// The practice's appointments, on the working days from that of [now] on.
List<DemoAppointmentBooked> demoPracticeAppointments(DateTime now) {
  final today = demoDateOf(now);
  final working = [
    for (var d = 0; d <= DateTime.daysPerWeek; d++)
      if (addCalendarDays(today, d) case final day
          when day.weekday < DateTime.saturday)
        day,
  ];
  return [
    for (final (n, a) in _booked.indexed)
      (
        id: 'practice-${n + 1}',
        serviceId: a.service,
        practitionerId: a.by,
        day: working[a.days],
        minute: a.at,
        memberId: 'practice-member-${a.client}',
      ),
  ];
}
