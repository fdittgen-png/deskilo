// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The courses a person is in, each as one entry of their list: the dates they still have a place on, and what is owed. A course
// they gave up stays an entry while its amount is open. Pure Dart.
import 'package:meta/meta.dart';

import 'session_courses.dart';

/// One course a person is in, or gave up and still owes.
@immutable
class CoursePlace {
  const CoursePlace({
    required this.course,
    required this.enrolment,
    required this.dates,
  });

  final SessionCourse course;
  final CourseEnrolment enrolment;

  /// The dates to come the person has a place on, the earliest first; none for a course given up.
  final List<CourseDate> dates;

  /// The course can be given up: the person is in it, with a place still to come.
  bool get cancellable => enrolment.active && dates.isNotEmpty;

  /// The course had an amount and nothing of it is open.
  bool get paid =>
      (enrolment.priceMinor ?? 0) > 0 && enrolment.openMinor == null;
}

/// The entries among [courses]; [holds] says whether the person has a place on a session.
List<CoursePlace> coursePlaces(
  Iterable<SessionCourse> courses,
  bool Function(String sessionId) holds,
) => [
  for (final course in courses)
    if (course.enrolment case final enrolment?)
      if (CoursePlace(
            course: course,
            enrolment: enrolment,
            dates: [
              if (enrolment.active)
                for (final d in course.dates)
                  if (holds(d.sessionId)) d,
            ],
          )
          case final place
          when place.cancellable || enrolment.openMinor != null)
        place,
];
