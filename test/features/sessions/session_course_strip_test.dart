// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The courses a person is in, above the classes on the booking page: one line each that leaves the classes in view, and opens
// the course as one entry.
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_courses.dart';
import 'package:deskilo/features/sessions/presentation/session_course_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'course_screen_kit.dart';

const _classes = ValueKey('classes');

/// Pumps the lines over the room the classes take, for a person who gave up the last of twenty dates.
Future<void> _pump(WidgetTester tester, Size size, double textScale) async {
  final course = testCourse(
    count: 20,
    enrolment: CourseEnrolment(
      id: 'e1',
      state: CourseEnrolmentState.active,
      priceMinor: 9000,
      currency: 'GBP',
      openMinor: 9000,
      cancelDeadline: kTestNow.add(const Duration(days: 5)),
    ),
  );
  await pumpCourseScreen(
    tester,
    FakeCourses(course),
    Column(
      children: [
        SessionCourseStrip(
          workspaceId: 'ws-1',
          memberId: 'm1',
          sessions: [
            BookableSession(
              id: 'd0',
              serviceName: 'Breathwork',
              startsAt: courseStart,
              endsAt: courseStart.add(const Duration(hours: 1)),
              capacity: 8,
              courseSeriesId: 'c1',
            ),
          ],
          mine: {
            for (final d in course.dates.take(19))
              d.sessionId: MySessionBooking(
                id: 'b-${d.sessionId}',
                sessionId: d.sessionId,
                state: SessionBookingState.booked,
              ),
          },
        ),
        const Expanded(child: SizedBox.expand(key: _classes)),
      ],
    ),
    size: size,
    textScale: textScale,
  );
}

void main() {
  for (final width in const [390.0, 768.0, 1440.0]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'at ${width.toInt()} px and text scale $scale: one line, the classes stay in view',
        (tester) async {
          await _pump(tester, Size(width, 844), scale);
          final line = find.byKey(const ValueKey('course-line-c1'));
          expect(line, findsOneWidget);
          expect(
            find.textContaining('19 dates to come · £90.00 open'),
            findsOneWidget,
          );
          expect(
            tester.getSize(find.byKey(_classes)).height,
            greaterThan(844 / 2),
          );
          await tester.tap(line);
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('course-entry-c1')), findsOneWidget);
          expect(
            find.byKey(const ValueKey('course-cancel-c1')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
