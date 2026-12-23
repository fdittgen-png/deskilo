// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app says of a course: its dates on the clock of its business, what it costs, what is owed of it, and how giving it
// up ended. An amount is worded as the price of a class is.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/class_price.dart';
import '../domain/course_places.dart';
import '../domain/session_courses.dart';
import 'class_price_words.dart' show classAmountText;

/// From how many places left on a date of a course on they are said; a date with more says nothing.
const _fewPlaces = 3;

/// The dates of one business in words: the reader's format on that business's clock.
class CourseClock {
  const CourseClock(this.format, this.wall);

  /// The clock of the business the reader works in.
  factory CourseClock.of(BuildContext context) {
    final format = businessClockFormatOf(context);
    return CourseClock(format, format.wall);
  }

  final AppFormat format;

  /// An instant as the clock of the business shows it.
  final DateTime Function(DateTime at) wall;

  /// The weekday and the date of [at].
  String day(DateTime at) =>
      format.dates(DateShape.weekdayDate).format(wall(at));

  /// The time of [at].
  String time(DateTime at) => format.wallTime(wall(at));

  /// [minor] of [currency] as the reader writes an amount.
  String amount(int minor, String currency) =>
      format.money(minor, currency: currency);

  /// The weekday, the date and the time of [at].
  String when(DateTime at) => '${day(at)}, ${time(at)}';
}

/// The price of [course], with its VAT where the business charges it.
String coursePriceText(
  AppLocalizations l10n,
  AppFormat format,
  SessionCourse course,
) => classAmountText(
  l10n,
  format,
  ClassPrice(
    sessionId: course.id,
    priceMinor: course.priceMinor,
    currency: course.currency,
    vatCharged: course.vatPercent != null,
    vatPercent: course.vatPercent,
  ),
);

/// What is open of [place], or that it is paid; null for a course without an amount.
String? courseMoneyText(
  AppLocalizations l10n,
  AppFormat format,
  CoursePlace place,
) => switch (place.enrolment.openMinor) {
  final open? => l10n.courseOpen(
    format.money(
      open,
      currency: place.enrolment.currency ?? place.course.currency,
    ),
  ),
  null => place.paid ? l10n.coursePaid : null,
};

/// How giving up [place] ended, by the server's [answer].
String courseCancelledText(
  AppLocalizations l10n,
  AppFormat format,
  CoursePlace place,
  CourseCancelled answer,
) => switch (answer) {
  CourseCancelled(:final openMinor?) => l10n.courseCancelledOpen(
    format.money(openMinor, currency: answer.currency),
  ),
  CourseCancelled(creditOpen: true) => l10n.courseCancelledCredit,
  CourseCancelled(late: true) when place.paid => l10n.courseCancelledKept,
  _ when (place.enrolment.priceMinor ?? 0) > 0 => l10n.courseCancelledNothing,
  _ => l10n.courseCancelled,
};

/// The [dates] of a course, one under the other: the day, the hours and, with [places], the places left where few are.
class CourseDateLines extends StatelessWidget {
  const CourseDateLines({
    super.key,
    required this.dates,
    required this.clock,
    this.places = false,
  });

  final List<CourseDate> dates;
  final CourseClock clock;

  /// Whether the places left are said: before the course is booked.
  final bool places;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final d in dates)
        Padding(
          key: ValueKey('course-date-${d.sessionId}'),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          // the hours go under the day where both do not fit on one line
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            children: [
              Text(clock.day(d.startsAt)),
              Text(
                [
                  '${clock.time(d.startsAt)}–${clock.time(d.endsAt)}',
                  if (places && d.placesLeft == 0)
                    context.l10n.sessionBookingFull(0)
                  else if (places && d.placesLeft <= _fewPlaces)
                    context.l10n.sessionBookingPlacesLeft(d.placesLeft),
                ].join(' · '),
              ),
            ],
          ),
        ),
    ],
  );
}
