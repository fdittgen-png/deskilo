// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/public_facets.dart';

String publicFacetLabel(AppLocalizations l, String id) => switch (PublicFacet.fromWire(id)) {
  PublicFacet.wifi => l.discoveryFacetAmenityWifi,
  PublicFacet.meetingRoom => l.discoveryFacetAmenityMeetingRoom,
  PublicFacet.kitchen => l.discoveryFacetAmenityKitchen,
  PublicFacet.printer => l.discoveryFacetAmenityPrinter,
  PublicFacet.parking => l.discoveryFacetAmenityParking,
  PublicFacet.bikeParking => l.discoveryFacetAmenityBikeParking,
  PublicFacet.stepFreeEntrance => l.discoveryFacetAccessibilityStepFreeEntrance,
  PublicFacet.accessibleToilet => l.discoveryFacetAccessibilityAccessibleToilet,
  PublicFacet.lift => l.discoveryFacetAccessibilityLift,
  PublicFacet.unknown => l.discoveryFieldNotPublished,
};

/// The days of [weekdays] (1 is Monday), each run of three and more by its two ends: "Mon–Fri", "Mon, Tue, Thu–Sat".
@visibleForTesting
String weekdayRuns(List<int> weekdays, String Function(int day) name) {
  final runs = <List<int>>[];
  for (final day in {...weekdays}.toList()..sort()) {
    runs.isNotEmpty && runs.last.last == day - 1 ? runs.last.add(day) : runs.add([day]);
  }
  return [
    for (final run in runs)
      if (run.length > 2) '${name(run.first)}–${name(run.last)}' else ...run.map(name),
  ].join(', ');
}

String publicOpeningHoursLine(BuildContext context, PublicOpeningHours? hours) {
  final l = context.l10n;
  if (hours == null) return l.discoveryFieldNotPublished;
  final note = hours.note;
  if (note != null) return '$note (${hours.timezone})';
  final weekdays = hours.weekdays!;
  if (weekdays.isEmpty) return l.discoveryHoursClosed;
  final format = appFormatOf(context);
  final names = format.dates(DateShape.weekday).dateSymbols.SHORTWEEKDAYS;
  String time(int minutes) => format.wallTime(
    DateTime.fromMillisecondsSinceEpoch(
      minutes * Duration.millisecondsPerMinute,
      isUtc: true,
    ),
  );
  return '${weekdayRuns(weekdays, (day) => names[day % DateTime.daysPerWeek])} · '
      '${time(hours.startMinutes!)}–${time(hours.endMinutes!)} (${hours.timezone})';
}
