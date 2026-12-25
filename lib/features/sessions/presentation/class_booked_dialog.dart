// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- what a person is told once a class is booked from the class directory: the class and who gives
// it, the business it is booked with, its day and time in that business's time zone (named, since the person may read
// it from elsewhere), and until when it is cancelled free. "Add to my calendar" writes the booked class's calendar file.
// Nothing here books: the dialog says what the server answered.
import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/workspace_calendar.dart' show WorkspaceCalendarUnavailable, workspaceLocationOf;
import '../../../core/trace/trace_logger.dart';
import '../domain/class_feed.dart';
import 'session_leader_words.dart';

/// [instant] on the wall clock of the IANA [zone]; null when no zone is named or it is not one this app knows.
DateTime? _zoneWall(DateTime instant, String? zone) {
  if (zone == null || zone.trim().isEmpty) return null;
  try {
    return tz.TZDateTime.from(instant, workspaceLocationOf(zone));
  } on WorkspaceCalendarUnavailable catch (e, st) {
    // an unknown zone is said in the reader's own clock, without a zone name
    TraceLogger.instance.log(TraceLevel.debug, 'sessions', 'a class names a zone this app does not know', error: e, stackTrace: st);
    return null;
  }
}

/// The day and time of [row], and its free cancellation, in the business's time zone when it names one.
({String when, String? zone, String? cancelBy}) classBookedWords(BuildContext context, AppFormat format, ClassListing row) {
  final l = context.l10n;
  final start = _zoneWall(row.start, row.timeZone);
  final end = _zoneWall(row.end, row.timeZone);
  final deadline = row.deadline;
  if (start == null || end == null) {
    return (
      when: '${format.datesAndTime(DateShape.weekdayDate, row.start)} – ${format.time(row.end)}',
      zone: null,
      cancelBy: deadline == null ? null : l.meCommitmentCancelBy(format.datesAndTime(DateShape.weekdayMonthDay, deadline)),
    );
  }
  final cancel = deadline == null ? null : _zoneWall(deadline, row.timeZone);
  return (
    when: '${format.dates(DateShape.weekdayDate).format(start)} ${format.wallTime(start)} – ${format.wallTime(end)}',
    zone: l.classBookedZone(row.timeZone!.trim()),
    cancelBy: cancel == null
        ? null
        : l.meCommitmentCancelBy('${format.dates(DateShape.weekdayMonthDay).format(cancel)} ${format.wallTime(cancel)}'),
  );
}

/// When [row] takes place on the clock of its business, where the reader of [format] has another; null where both read the
/// same or its zone is not known.
String? classTimeThere(BuildContext context, AppFormat format, ClassListing row) {
  final there = _zoneWall(row.start, row.timeZone);
  if (there == null) return null;
  final sameDay = format.date(row.start) == format.calendarDay(there);
  if (sameDay && format.time(row.start) == format.wallTime(there)) return null;
  final words = classBookedWords(context, format, row);
  return [words.when, ?words.zone].join('\n');
}

/// The confirmation of the booked [row]; [onCalendar] null offers no calendar file.
class ClassBookedDialog extends StatelessWidget {
  const ClassBookedDialog({super.key, required this.row, required this.format, this.onCalendar});

  final ClassListing row;
  final AppFormat format;
  final VoidCallback? onCalendar;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final words = classBookedWords(context, format, row);
    return AlertDialog(
      key: const ValueKey('class-booked'),
      title: Text(l.classBookedTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(row.service, style: theme.textTheme.titleMedium),
            if (leadersSentence(l, row.leaderNames) case final who?) Text(who, key: const ValueKey('class-booked-leaders')),
            if (row.name case final business?) Text(business, key: const ValueKey('class-booked-business')),
            const SizedBox(height: AppSpacing.sm),
            Text(words.when, key: const ValueKey('class-booked-when')),
            if (words.zone case final zone?)
              Text(zone, key: const ValueKey('class-booked-zone'), style: theme.textTheme.bodySmall),
            if (words.cancelBy case final cancelBy?) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(cancelBy, key: const ValueKey('class-booked-cancel-by')),
            ],
          ],
        ),
      ),
      actions: [
        if (onCalendar case final add?)
          TextButton.icon(
            key: const ValueKey('class-booked-calendar'),
            onPressed: add,
            icon: const Icon(Icons.event_available_outlined),
            label: Text(l.classAddToCalendar),
          ),
        FilledButton(
          key: const ValueKey('class-booked-done'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.commonDone),
        ),
      ],
    );
  }
}
