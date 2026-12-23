// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why something about a course was refused, in words: a booking of it, a session of it booked alone, its set-up on the
// timetable. On a screen the date and the price the refusal names are written as the person reads them.
import 'package:flutter/widgets.dart' show BuildContext;

import '../../../core/data/server_error.dart';
import '../../../core/i18n/app_format.dart' show DateShape;
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_booking_refusal.dart';
import '../domain/session_course_refusal.dart';
import '../domain/session_refusal.dart';
import '../domain/timetable_course.dart';

/// The words of [reason] where it is about a course; null for any other.
String? courseBookingWords(
  AppLocalizations l10n,
  SessionBookingRefusal reason,
  String? details,
) => switch (reason) {
  SessionBookingRefusal.courseOnly => switch (CourseRefusalFacts.of(details)
      .course) {
    final course? => l10n.refusalCourseOnly(course),
    null => l10n.refusalCourseOnlyUnnamed,
  },
  SessionBookingRefusal.priceChanged => l10n.refusalCoursePriceChanged,
  SessionBookingRefusal.purchaseRunning => l10n.refusalCoursePurchaseRunning,
  _ => null,
};

/// The words of a timetable rule about a course, by the [details] the server names; null for any other rule.
String? courseRuleWords(AppLocalizations l10n, String? details) =>
    switch (details) {
      'course_malformed' => l10n.refusalCourseMalformed,
      'course_title' => l10n.refusalCourseTitle(TimetableCourseLimits.maxTitle),
      'course_occurrences' => l10n.refusalCourseOccurrences(
        TimetableCourseLimits.minOccurrences,
        TimetableCourseLimits.maxOccurrences,
      ),
      'course_price' => l10n.refusalCoursePrice,
      'course_not_offered' => l10n.refusalCourseNotOffered,
      'course_series_unknown' => l10n.refusalCourseUnknown,
      'course_occurrences_held' => l10n.refusalCourseHeld,
      _ => null,
    };

/// What a screen says of [error], a course not booked or not given up: the full date by name, the price as it is now, else
/// the refusal's own words.
String courseRefusedText(BuildContext context, Object error) {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final details = serverErrorDetails(error);
  final facts = CourseRefusalFacts.of(details);
  final day = switch (facts.startsAt) {
    final at? => format.dates(DateShape.weekdayDate).format(format.wall(at)),
    null => null,
  };
  return switch ((
        SessionRefusal.of(serverErrorCode(error), details).reason,
        facts,
      )) {
        (SessionBookingRefusal.full, _) when day != null =>
          l10n.refusalCourseDateFull(day),
        (SessionBookingRefusal.offerExpired, _) when day != null =>
          l10n.refusalCourseOfferGone(day),
        (
          SessionBookingRefusal.priceChanged,
          CourseRefusalFacts(:final priceMinor?, :final currency?),
        ) =>
          l10n.refusalCoursePriceNow(
            format.money(priceMinor, currency: currency),
          ),
        _ => null,
      } ??
      knownRefusalText(l10n, error) ??
      l10n.sessionSaveFailed;
}
