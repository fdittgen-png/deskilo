// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The course a timetable entry gives: its title, how many sessions it has and, when it has one of its own, its price. Read
// with the entry and sent with it (`session_entry_save`).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// The bounds the server checks.
abstract final class TimetableCourseLimits {
  static const int maxTitle = 120;
  static const int minOccurrences = 1;
  static const int maxOccurrences = 200;
}

/// What the form can see is wrong with a course before it saves; the server keeps every rule.
enum TimetableCourseProblem {
  titleMissing,
  titleTooLong,
  occurrencesOutOfRange,
}

/// The rules of a course a save is refused for, as the server names them in the detail of DKO01.
enum TimetableCourseRule {
  malformed('course_malformed'),
  title('course_title'),
  occurrences('course_occurrences'),
  occurrencesHeld('course_occurrences_held'),
  price('course_price'),
  notOffered('course_not_offered'),
  seriesUnknown('course_series_unknown');

  const TimetableCourseRule(this.wire);

  final String wire;

  /// The rule [detail] names; null for a detail that is about no course.
  static TimetableCourseRule? of(String? detail) =>
      values.where((rule) => rule.wire == detail).firstOrNull;
}

/// A course as its timetable entry sets it up.
@immutable
class TimetableCourse {
  const TimetableCourse({
    required this.title,
    required this.occurrences,
    this.priceMinor,
  });

  /// Reads the row of a course (`session_course_series`).
  factory TimetableCourse.fromRow(Object? row) {
    final r = JsonReader.of(row, context: 'session_course_series');
    return TimetableCourse(
      title: r.string('title'),
      occurrences: r.integer('occurrences'),
      priceMinor: r.intOrNull('price_minor'),
    );
  }

  final String title;

  /// How many sessions the course has, from its first day.
  final int occurrences;

  /// The price of this course; null for the price of its service.
  final int? priceMinor;

  /// What is wrong with it.
  Set<TimetableCourseProblem> get problems => {
    if (title.trim().isEmpty) TimetableCourseProblem.titleMissing,
    if (title.trim().length > TimetableCourseLimits.maxTitle)
      TimetableCourseProblem.titleTooLong,
    if (occurrences < TimetableCourseLimits.minOccurrences ||
        occurrences > TimetableCourseLimits.maxOccurrences)
      TimetableCourseProblem.occurrencesOutOfRange,
  };

  /// The `course` of the entry sent; a price left out is the price of the service.
  Map<String, Object?> toPayload() => {
    'title': title.trim(),
    'occurrences': occurrences,
    'price_minor': priceMinor,
  };
}
