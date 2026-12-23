// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the tests of the screens of a course share: a course, a port that answers what it is told to, and the page.
import 'package:deskilo/features/sessions/domain/session_join_requests.dart';
import 'package:deskilo/features/sessions/providers/session_course_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// The first evening: a week after the tests' time.
final courseStart = DateTime.utc(
  kTestNow.year,
  kTestNow.month,
  kTestNow.day + 7,
  18,
  30,
);

/// A course of [count] weekly dates, the session [first] the first of them.
SessionCourse testCourse({
  int count = 6,
  String first = 'd0',
  int price = 9000,
  int deduct = 0,
  int places = 8,
  DateTime? fullAt,
  SessionJoinMode join = SessionJoinMode.direct,
  CourseEnrolment? enrolment,
}) => SessionCourse(
  id: 'c1',
  title: 'Breathwork: six evenings',
  serviceId: 's1',
  occurrences: count,
  priceMinor: price,
  currency: 'GBP',
  deductMinor: deduct,
  firstFullAt: fullAt,
  join: join,
  enrolment: enrolment,
  dates: [
    for (var n = 0; n < count; n++)
      CourseDate(
        sessionId: n == 0 ? first : 'd$n',
        startsAt: courseStart.add(Duration(days: 7 * n)),
        endsAt: courseStart.add(Duration(days: 7 * n, hours: 1)),
        placesLeft: places,
      ),
  ],
);

/// Reads [course] as it stands; answers each command with what [answers] holds next, an exception is thrown.
class FakeCourses implements SessionCoursePort {
  FakeCourses(this.course, [this.answers = const []]);

  SessionCourse course;
  final List<Object> answers;

  /// The amounts agreed, the request ids and the person of each booking.
  final List<({String id, String member, int minor})> booked = [];

  /// The request id and the enrolment of each cancellation.
  final List<({String id, String enrolment})> cancelled = [];

  T _next<T>() {
    final answer = answers[booked.length + cancelled.length - 1];
    if (answer is Exception) throw answer;
    return answer as T;
  }

  @override
  Future<List<SessionCourse>> courses(
    String workspaceId, {
    String? memberId,
  }) async => [course];

  @override
  Future<CourseBooked> book(
    String workspaceId, {
    required String requestId,
    required String courseSeriesId,
    required String memberId,
    required int agreedMinor,
  }) async {
    booked.add((id: requestId, member: memberId, minor: agreedMinor));
    return _next();
  }

  @override
  Future<CourseCancelled> cancel(
    String workspaceId, {
    required String requestId,
    required String enrolmentId,
  }) async {
    cancelled.add((id: requestId, enrolment: enrolmentId));
    return _next();
  }
}

/// Pumps [home] at [size] and [textScale], over [port].
Future<void> pumpCourseScreen(
  WidgetTester tester,
  FakeCourses port,
  Widget home, {
  Size size = const Size(390, 844),
  double textScale = 1,
  SessionJoinRequestPort? requests,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionJoinRequests: requests),
        sessionCoursePortProvider.overrideWithValue(port),
        courseCancelHoursProvider.overrideWith((ref, key) => 24),
        ...overrides,
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The text of the widget keyed [key].
String? textAt(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data;
