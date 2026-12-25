// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two activities of Studio Brighton: yoga and Pilates, its classes of the years behind it, and French, which it takes
// on. Each is a category of its services with its own room and its own people. The French has a class on the timetable, a
// private lesson booked as an appointment, prices of its own, a pass for it alone and one for both activities. All of it
// is new: the first class is more than a week ahead, nobody booked it yet and nothing of it was ever sold, so what the
// studio counts and earned stays as it was.
import '../../../features/money/domain/service_category.dart';
import '../../../features/money/domain/service_item.dart';
import '../demo_space_ids.dart';
import 'demo_course_features.dart';
import 'demo_session_facts.dart' show demoStudioARoomId;

/// The categories of the two activities.
const demoStudioYogaCategoryId = '$demoStudioSpaceId-cat-yoga';
const demoStudioLanguagesCategoryId = '$demoStudioSpaceId-cat-languages';

/// How they are called.
const demoStudioYogaCategory = 'Yoga & Pilates', demoStudioLanguagesCategory = 'Languages';

/// The room of the French, and the one who teaches it: nobody real, and no member of the studio.
const demoLanguageRoomId = 'demo-studio-room-language';
const demoStudioTutorId = 'demo-studio-colette';

/// The class of French and the private lesson.
const demoStudioFrenchClassId = 'demo-service-french-beginners';
const demoStudioFrenchLessonId = 'demo-studio-french-lesson';

/// The pass for the French alone and the one for both activities.
const demoStudioLanguagePassId = 'demo-studio-product-languages';
const demoStudioBothPassId = 'demo-studio-product-both';

/// The two activities as the studio set them up, behind its general categories: yoga speaks the words of its kind, a
/// teacher; the French has its own, a tutor.
const demoStudioActivities = [
  ServiceCategory(
    id: demoStudioYogaCategoryId,
    code: 'c_yoga',
    label: demoStudioYogaCategory,
    sortOrder: 40,
    retired: false,
    activity: ServiceActivity(
      variant: 'studio',
      roomIds: {demoStudioARoomId},
      practitionerIds: {'demo-studio-dalia', 'demo-studio-emil'},
    ),
  ),
  ServiceCategory(
    id: demoStudioLanguagesCategoryId,
    code: 'c_languages',
    label: demoStudioLanguagesCategory,
    sortOrder: 50,
    retired: false,
    activity: ServiceActivity(
      variant: 'languages',
      words: {
        'en': {'sessionTimetablePractitioner': 'Tutor', 'sessionPractitionersTitle': 'Tutors'},
        'de': {'sessionTimetablePractitioner': 'Sprachlehrkraft', 'sessionPractitionersTitle': 'Sprachlehrkräfte'},
        'fr': {'sessionTimetablePractitioner': 'Tuteur', 'sessionPractitionersTitle': 'Tuteurs'},
        'es': {'sessionTimetablePractitioner': 'Tutor', 'sessionPractitionersTitle': 'Tutores'},
        'it': {'sessionTimetablePractitioner': 'Tutor', 'sessionPractitionersTitle': 'Tutor'},
      },
      roomIds: {demoLanguageRoomId},
      practitionerIds: {demoStudioTutorId},
    ),
  ),
];

/// What the studio offers in French, in pence. The private lesson asks for no kind of room: the room of its activity is
/// what it is given in.
const demoStudioLanguageServices = [
  ServiceItem(
    id: demoStudioFrenchClassId,
    workspaceId: demoStudioSpaceId,
    name: 'French for beginners',
    priceCents: 1600,
    active: true,
    category: demoStudioLanguagesCategory,
    categoryId: demoStudioLanguagesCategoryId,
    durationMinutes: 60,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.klass,
      usualCapacity: 8,
      roomKind: 'Classroom',
      delivery: ServiceDelivery.onSite,
    ),
  ),
  ServiceItem(
    id: demoStudioFrenchLessonId,
    workspaceId: demoStudioSpaceId,
    name: 'Private French lesson',
    priceCents: 3500,
    active: true,
    category: demoStudioLanguagesCategory,
    categoryId: demoStudioLanguagesCategoryId,
    durationMinutes: 60,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.appointment,
      usualCapacity: 1,
      delivery: ServiceDelivery.onSite,
      appointment: AppointmentTimes(step: 60),
    ),
  ),
];

/// The room the French is given in.
const demoStudioLanguageRoom =
    SessionRoom(id: demoLanguageRoomId, name: 'Language room', kind: 'Classroom', capacity: 8);

/// Who teaches it: the class on Tuesday evenings, private lessons on Tuesday and Thursday afternoons.
const demoStudioTutor = SessionPractitioner(
  id: demoStudioTutorId,
  displayName: 'Colette Marchetti',
  publicConsent: true,
  serviceIds: {demoStudioFrenchClassId, demoStudioFrenchLessonId},
  hours: [
    (weekday: DateTime.tuesday, startMinute: 15 * 60, endMinute: 20 * 60),
    (weekday: DateTime.thursday, startMinute: 14 * 60, endMinute: 17 * 60),
  ],
);

/// She is an employee of the studio, for both.
PractitionerEngagement demoStudioTutorEngagement() => PractitionerEngagement(
  id: 'demo-studio-engagement-colette',
  practitionerId: demoStudioTutorId,
  kind: EngagementKind.employee,
  validFrom: DateTime(2026),
  employed: true,
);

/// The first class of French, seen on [today]: the first Tuesday more than a week ahead, so that the coming seven days the
/// studio counts hold the classes they held.
DateTime demoStudioFrenchStart(DateTime today) {
  final ahead = (DateTime.tuesday - today.weekday) % DateTime.daysPerWeek;
  return DateTime(today.year, today.month, today.day + ahead + (ahead == 0 ? 2 : 1) * DateTime.daysPerWeek);
}

/// The class on the timetable, every Tuesday evening from then on.
TimetableEntry demoStudioFrenchEntry(DateTime today) => TimetableEntry(
  id: 'demo-studio-$demoStudioFrenchClassId-${DateTime.tuesday}',
  serviceId: demoStudioFrenchClassId,
  practitionerId: demoStudioTutorId,
  roomId: demoLanguageRoomId,
  weekday: DateTime.tuesday,
  startMinute: 18 * 60,
  durationMinutes: 60,
  capacity: 8,
  validFrom: demoStudioFrenchStart(today),
);

/// The pass for the French alone, and the one for both activities; the studio's other passes stay for everything.
const demoStudioActivityPasses = [
  SessionProduct(
    id: demoStudioLanguagePassId,
    kind: SessionProductKind.sessionPass,
    name: 'Five French classes',
    sessions: 5,
    validityDays: 90,
    categoryIds: {demoStudioLanguagesCategoryId},
    priceMinor: 7000,
    currency: 'GBP',
  ),
  SessionProduct(
    id: demoStudioBothPassId,
    kind: SessionProductKind.sessionPass,
    name: 'Yoga and French, ten classes',
    sessions: 10,
    validityDays: 180,
    categoryIds: {demoStudioYogaCategoryId, demoStudioLanguagesCategoryId},
    priceMinor: 13000,
    currency: 'GBP',
  ),
];
