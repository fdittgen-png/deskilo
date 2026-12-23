// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of a course set up with its timetable entry, in memory, as the server's save keeps them: the refusals with the
// same details, for the Demo and the tests.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/session_timetable.dart';
import '../domain/timetable_course.dart';

/// The course an entry saved from [draft] gives, or null for a class. [held] is the entry of the same service it changes,
/// [offered] whether that service is offered as a course, [booked] how many of its sessions somebody booked.
TimetableCourse? checkedTimetableCourse(
  TimetableEntryDraft draft, {
  required TimetableEntry? held,
  required bool offered,
  required int booked,
}) {
  final series = draft.courseSeriesId ?? held?.courseSeriesId;
  if (draft.courseSeriesId != null &&
      draft.courseSeriesId != held?.courseSeriesId) {
    throw _rule(TimetableCourseRule.seriesUnknown.wire);
  }
  final course = draft.course;
  if (course == null) {
    if (series == null && offered) throw _rule('course_series_required');
    return draft.courseSeriesId == null ? null : held?.course;
  }
  if (series == null && !offered) {
    throw _rule(TimetableCourseRule.notOffered.wire);
  }
  final problems = course.problems;
  if (problems.contains(TimetableCourseProblem.titleMissing) ||
      problems.contains(TimetableCourseProblem.titleTooLong)) {
    throw _rule(TimetableCourseRule.title.wire);
  }
  if (problems.isNotEmpty) throw _rule(TimetableCourseRule.occurrences.wire);
  if ((course.priceMinor ?? 0) < 0) throw _rule(TimetableCourseRule.price.wire);
  if (course.occurrences < (held?.course?.occurrences ?? 0) &&
      course.occurrences < booked) {
    throw _rule(TimetableCourseRule.occurrencesHeld.wire, hint: '$booked');
  }
  return course;
}

PostgrestException _rule(String detail, {String? hint}) => PostgrestException(
  message: 'course: $detail',
  code: DkCode.dko01,
  details: detail,
  hint: hint,
);
