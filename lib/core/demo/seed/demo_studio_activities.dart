// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two activities of Studio Brighton: yoga and Pilates, its classes of the years behind it, and French, which it takes
// on. Each is a category of its services with its own room and its own people. The French has a class on the timetable, a
// private lesson booked as an appointment, prices of its own, a pass for it alone and one for both activities. All of it
// is new: the first class is more than a week ahead, nobody booked it yet and nothing of it was ever sold, so what the
// studio counts and earned stays as it was.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:meta/meta.dart' show visibleForTesting;

import '../demo_space_ids.dart';
import 'demo_course_features.dart';
import 'demo_offer_domain.dart';
import 'demo_session_facts.dart' show demoStudioARoomId;

/// The categories of the two activities.
const demoStudioYogaCategoryId = '$demoStudioSpaceId-cat-yoga';
const _languagesCategoryId = '$demoStudioSpaceId-cat-languages';

/// How they are called.
const demoStudioYogaCategory = 'Yoga & Pilates', _languagesCategory = 'Languages';

/// The room of the French, and the one who teaches it.
@visibleForTesting
const demoLanguageRoomId = 'demo-studio-room-language';
const demoStudioTutorId = 'demo-studio-priya';

/// The member she is: a customer of the studio, who takes its breathwork course and teaches French there.
const demoStudioTutorMemberId = 'brighton-customer-shah';

/// The supplier her own lessons are, whom her engagement as an independent contractor names.
const demoStudioTutorSupplier = Supplier(
  id: 'demo-studio-supplier-priya',
  number: '3',
  name: 'Priya Shah Languages',
  contact: 'Priya Shah',
  city: 'Brighton',
);

/// The class of French and the private lesson.
const demoStudioFrenchClassId = 'demo-service-french-beginners';
@visibleForTesting
const demoStudioFrenchLessonId = 'demo-studio-french-lesson';

/// The pass for the French alone and the one for both activities.
const _languagePassId = 'demo-studio-product-languages';
const _bothPassId = 'demo-studio-product-both';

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
    id: _languagesCategoryId,
    code: 'c_languages',
    label: _languagesCategory,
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
    category: _languagesCategory,
    categoryId: _languagesCategoryId,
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
    category: _languagesCategory,
    categoryId: _languagesCategoryId,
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
  displayName: 'Priya Shah',
  linkedToMember: true,
  memberId: demoStudioTutorMemberId,
  publicConsent: true,
  serviceIds: {demoStudioFrenchClassId, demoStudioFrenchLessonId},
  hours: [
    (weekday: DateTime.tuesday, startMinute: 15 * 60, endMinute: 20 * 60),
    (weekday: DateTime.thursday, startMinute: 14 * 60, endMinute: 17 * 60),
  ],
);

/// She works for the studio as an independent contractor, for both.
PractitionerEngagement demoStudioTutorEngagement() => PractitionerEngagement(
  id: 'demo-studio-engagement-priya',
  practitionerId: demoStudioTutorId,
  kind: EngagementKind.contractor,
  validFrom: DateTime(2026, 9),
  supplierId: demoStudioTutorSupplier.id,
  supplierName: demoStudioTutorSupplier.name,
);

/// The first class of French, seen on [today]: the first Tuesday more than a week ahead, so that the coming seven days the
/// studio counts hold the classes they held.
DateTime _frenchStart(DateTime today) {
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
  validFrom: _frenchStart(today),
);

/// The pass for the French alone, and the one for both activities; the studio's other passes stay for everything.
const demoStudioActivityPasses = [
  SessionProduct(
    id: _languagePassId,
    kind: SessionProductKind.sessionPass,
    name: 'Five French classes',
    sessions: 5,
    validityDays: 90,
    categoryIds: {_languagesCategoryId},
    priceMinor: 7000,
    currency: 'GBP',
  ),
  SessionProduct(
    id: _bothPassId,
    kind: SessionProductKind.sessionPass,
    name: 'Yoga and French, ten classes',
    sessions: 10,
    validityDays: 180,
    categoryIds: {demoStudioYogaCategoryId, _languagesCategoryId},
    priceMinor: 13000,
    currency: 'GBP',
  ),
];
