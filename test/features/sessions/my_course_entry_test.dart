// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A course in the person's own list: one entry with its dates folded into it, each of which can be given up alone; a course
// given up but still owed stays; a host that has no courses leaves its classes one by one.
import 'package:deskilo/core/data/host_read.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/my_sessions_list.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_courses.dart';
import 'package:deskilo/features/sessions/presentation/my_sessions_list_section.dart';
import 'package:deskilo/features/sessions/providers/my_course_providers.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'course_screen_kit.dart';

const _studio = PersonalSource(
  installationId: 'inst-a',
  workspaceIds: ['ws-1'],
  labels: ['Studio Brighton'],
);

/// The person's bookings on the one host.
class _Classes implements MySessionsRepository {
  _Classes(this.rows);

  final List<MySessionItem> rows;

  @override
  Future<MySessionsPage> page(PersonalSource source, HostQuery query) async =>
      MySessionsPage(
        items: rows,
        next: null,
        hasMore: false,
        zones: const {'ws-1': 'Europe/London'},
      );
}

/// A host of a release without courses.
class _NoCourses extends FakeCourses {
  _NoCourses() : super(testCourse());

  @override
  Future<List<SessionCourse>> courses(
    String workspaceId, {
    String? memberId,
  }) async => throw StateError('no such function');
}

/// The booking of the session [sessionId], [day] days after the first date of the course.
MySessionItem _item(
  String sessionId,
  int day, {
  SessionBookingState state = SessionBookingState.booked,
}) => MySessionItem(
  id: 'b-$sessionId',
  workspaceId: 'ws-1',
  workspaceName: 'Studio Brighton',
  sessionId: sessionId,
  serviceId: 's1',
  serviceName: 'Breathwork',
  practitionerName: 'Dalia',
  roomName: 'Room A',
  startsAt: courseStart.add(Duration(days: day)),
  endsAt: courseStart.add(Duration(days: day, hours: 1)),
  state: state,
  stateWire: state.wire,
  canCheckIn: false,
  memberId: 'm1',
  cancelDeadline: kTestNow.subtract(const Duration(hours: 1)),
);

/// The three dates of the course, the last in [last], and a class of its own.
List<MySessionItem> _rows([
  SessionBookingState last = SessionBookingState.booked,
]) => [
  _item('d0', 0),
  _item('yoga', 1),
  _item('d1', 7),
  _item('d2', 14, state: last),
];

CourseEnrolment _enrolment(CourseEnrolmentState state) => CourseEnrolment(
  id: 'e1',
  state: state,
  priceMinor: 9000,
  currency: 'GBP',
  openMinor: 9000,
  cancelDeadline: kTestNow.add(const Duration(days: 5)),
);

/// Pumps the upcoming classes of the person with [rows], over the courses of [port].
Future<void> _pump(
  WidgetTester tester,
  FakeCourses port,
  List<MySessionItem> rows,
) => pumpCourseScreen(
  tester,
  port,
  SingleChildScrollView(
    child: MySessionsListSection(
      query: HostQuery(
        from: kTestNow,
        to: kTestNow.add(const Duration(days: 60)),
      ),
      tab: MySessionsTab.upcoming,
    ),
  ),
  overrides: [
    mySessionsSourcesProvider.overrideWith((ref) async => [_studio]),
    mySessionsLimitsProvider.overrideWith(
      (ref) async => const PersonalReadLimits(
        windowDays: 7,
        maxDays: 60,
        concurrency: 4,
        timeout: Duration(seconds: 12),
      ),
    ),
    mySessionsRepositoryProvider.overrideWithValue(_Classes(rows)),
    mySessionCoursePortProvider.overrideWith((ref, source) => port),
  ],
);

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets(
    'one entry for the course, its dates inside; giving up one says the amount stays the same',
    (tester) async {
      final port = FakeCourses(
        testCourse(
          count: 3,
          enrolment: _enrolment(CourseEnrolmentState.active),
        ),
      );
      await _pump(tester, port, _rows());
      expect(_key('course-entry-c1'), findsOneWidget);
      expect(find.text('3 dates to come'), findsOneWidget);
      expect(_key('my-session-card-inst-a-b-yoga'), findsOneWidget);
      expect(_key('my-session-card-inst-a-b-d0'), findsNothing);
      await tester.tap(find.text('3 dates to come'));
      await tester.pumpAndSettle();
      final date = _key('my-session-card-inst-a-b-d0');
      expect(date, findsOneWidget);
      await tester.ensureVisible(date);
      await tester.pumpAndSettle();
      await tester.tap(date);
      await tester.pumpAndSettle();
      await tester.tap(_key('my-session-cancel-inst-a-b-d0'));
      await tester.pumpAndSettle();
      final question = textAt(tester, 'my-session-question')!;
      expect(question, contains('The amount of the course does not change.'));
      expect(
        question,
        isNot(contains('has passed')),
        reason: 'one date of a course is never late',
      );
    },
  );

  testWidgets('a date given up is not counted', (tester) async {
    final port = FakeCourses(
      testCourse(count: 3, enrolment: _enrolment(CourseEnrolmentState.active)),
    );
    await _pump(tester, port, _rows(SessionBookingState.cancelled));
    expect(find.text('2 dates to come'), findsOneWidget);
  });

  testWidgets('cancelled on the host it was read from', (tester) async {
    final port = FakeCourses(
      testCourse(count: 3, enrolment: _enrolment(CourseEnrolmentState.active)),
      const [
        CourseCancelled(
          enrolmentId: 'e1',
          state: CourseEnrolmentState.cancelled,
          currency: 'GBP',
        ),
      ],
    );
    await _pump(tester, port, _rows());
    await tester.tap(_key('course-cancel-c1'));
    await tester.pumpAndSettle();
    port.course = testCourse(count: 3);
    await tester.tap(_key('course-cancel-confirm'));
    await tester.pumpAndSettle();
    expect(port.cancelled.single.enrolment, 'e1');
    expect(_key('course-entry-c1'), findsNothing);
  });

  testWidgets('given up but owed: the entry stays with its open amount', (
    tester,
  ) async {
    final port = FakeCourses(
      testCourse(
        count: 3,
        enrolment: _enrolment(CourseEnrolmentState.cancelled),
      ),
    );
    await _pump(tester, port, [
      for (final (n, id) in ['d0', 'd1', 'd2'].indexed)
        _item(id, 7 * n, state: SessionBookingState.cancelled),
    ]);
    expect(textAt(tester, 'course-money-c1'), '£90.00 open');
    expect(_key('course-cancel-c1'), findsNothing);
  });

  testWidgets('a host without courses: its classes stand one by one', (
    tester,
  ) async {
    await _pump(tester, _NoCourses(), _rows());
    expect(_key('course-entry-c1'), findsNothing);
    expect(_key('my-session-card-inst-a-b-d0'), findsOneWidget);
  });
}
