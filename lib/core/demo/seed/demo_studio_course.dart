// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton's course: Breathwork, six Monday evenings from 19:00 to 20:00 with Dalia in Studio A, right after her
// Yoga Flow, for eight people at 90.00 for the whole course. It starts on the first Monday at least two days ahead, so
// that it may still be booked and given up in time whatever day the Demo is opened; the studio's closure day is a
// Wednesday, so no evening falls on it. Two people are in it: Ellie Hughes,
// whose place is settled by one invoice, and Priya Shah, who still owes 90.00. The studio is registered for no VAT, so
// nothing is added.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../features/money/domain/service_item.dart';
import '../../../features/sessions/providers/session_providers.dart'
    show TimetableCourse, TimetableEntry;
import '../data/demo_money.dart';
import '../demo_space_ids.dart' show demoStudioSpaceId;

const demoStudioCourseServiceId = 'demo-studio-breathwork';
const demoStudioCourseSeriesId = 'demo-studio-breathwork-evenings';
const demoStudioCourseEntryId = 'demo-studio-breathwork-monday';
const demoStudioCourseTitle = 'Breathwork: six evenings';

/// What the whole course costs, in pence.
const demoStudioCoursePriceMinor = 9000;

/// The service of the studio's catalogue that is given as a course, its price that of the whole course.
const demoBrightonCourse = ServiceItem(
  id: demoStudioCourseServiceId,
  workspaceId: demoStudioSpaceId,
  name: 'Breathwork course',
  priceCents: demoStudioCoursePriceMinor,
  active: true,
  durationMinutes: 60,
  session: ServiceSessionFacts(
    offeredAs: ServiceOffer.course,
    usualCapacity: 8,
    roomKind: 'Studio',
    delivery: ServiceDelivery.onSite,
  ),
);

/// Who is in the course when the Demo starts: the one settled by an invoice, and the one who still owes it.
const demoStudioCoursePaid = (
  memberId: 'brighton-customer-hughes',
  name: 'Ellie Hughes',
);
const demoStudioCourseOpen = (
  memberId: 'brighton-customer-shah',
  name: 'Priya Shah',
);

const demoStudioCourseInvoiceId = 'demo-studio-course-invoice',
    demoStudioCourseInvoiceNumber = 'SB-2026-0002';

/// The first evening of the course, seen on [today]: the first Monday at least two days ahead.
DateTime demoStudioCourseStart(DateTime today) {
  final ahead = (DateTime.monday - today.weekday) % DateTime.daysPerWeek;
  return DateTime(
    today.year,
    today.month,
    today.day + (ahead < 2 ? ahead + DateTime.daysPerWeek : ahead),
  );
}

/// The course on the studio's timetable.
TimetableEntry demoStudioCourseEntry(DateTime today) => TimetableEntry(
  id: demoStudioCourseEntryId,
  serviceId: demoStudioCourseServiceId,
  practitionerId: 'demo-studio-dalia',
  roomId: 'demo-studio-room-a',
  weekday: DateTime.monday,
  startMinute: 19 * 60,
  durationMinutes: 60,
  capacity: 8,
  validFrom: demoStudioCourseStart(today),
  courseSeriesId: demoStudioCourseSeriesId,
  course: const TimetableCourse(title: demoStudioCourseTitle, occurrences: 6),
);

/// The evenings of the course, which are all booked.
Set<DateTime> demoStudioCourseDates(DateTime today) {
  final start = demoStudioCourseStart(today);
  return {
    for (
      var week = 0;
      week < demoStudioCourseEntry(today).course!.occurrences;
      week++
    )
      DateTime(
        start.year,
        start.month,
        start.day + week * DateTime.daysPerWeek,
      ),
  };
}

/// The one invoice of Ellie's place, issued on [today], one line for the whole course.
void seedStudioCourseInvoice(DemoMoney money, DateTime today) =>
    money.invoices.add(
      Invoice(
        id: demoStudioCourseInvoiceId,
        workspaceId: demoStudioSpaceId,
        memberId: demoStudioCoursePaid.memberId,
        number: demoStudioCourseInvoiceNumber,
        issuedAt: DateTime(today.year, today.month, today.day),
        title: demoStudioCourseTitle,
        lines: [
          const InvoiceLine(
            label: demoStudioCourseTitle,
            amountCents: demoStudioCoursePriceMinor,
          ),
        ],
        totalCents: demoStudioCoursePriceMinor,
        currency: 'GBP',
        memberName: demoStudioCoursePaid.name,
        memberAddress: '',
        workspaceName: 'Studio Brighton',
        workspaceAddress: '12 Kensington Gardens, BN1 4AL Brighton',
        issuerName: 'Ada',
        signature: 'c' * 64,
        keepsOriginal: true,
      ),
    );
