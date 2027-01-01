// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a change of the timetable leaves alone today, said before it is made: classes that have begun, classes whose new
// hour is over, and the first day of a new class whose hour is over today.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/ui/form_kit.dart';
import '../../money/providers/business_day_provider.dart';
import '../domain/class_begun.dart';
import '../domain/class_plan.dart';
import '../domain/session_change_set.dart';
import '../domain/session_plan.dart';
import '../domain/session_timetable.dart';
import '../providers/session_plan_providers.dart';
import 'session_timetable_fields.dart';

/// One sentence for each class of [stays], three at most and then how many more, and the first day of a new class
/// ([hourOver]). Nothing where there is nothing to say.
class ClassBegunNote extends StatelessWidget {
  const ClassBegunNote({required this.stays, required this.calendar, this.hourOver, super.key});

  /// How many classes are named before the rest is counted.
  static const named = 3;

  final List<ClassStays> stays;
  final WorkspaceCalendar calendar;
  final ({DateTime? first})? hourOver;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, format = businessClockFormatOf(context);
    final lines = [
      for (final (:session, :reason) in stays.take(named))
        if (format.wallTime(calendar.wall(session.startsAt)) case final time)
          reason == BegunReason.hasBegun ? l10n.classBegunStays(time) : l10n.classHourOverStays(time),
      if (stays.length > named) l10n.classBegunMore(stays.length - named),
      ?switch (hourOver) {
        (first: final first?) => l10n.classHourOverFirst(format.dates(DateShape.weekdayMonthDay).format(first)),
        (first: null) => l10n.classHourOverNone,
        null => null,
      },
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: ListTile(
        key: const ValueKey('class-begun-note'),
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.schedule_outlined),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final line in lines) Text(line)],
        ),
      ),
    );
  }
}

/// The note under the form of a class: what the entry [held], changed as the form says, leaves alone today, or the first
/// day of the new class the form describes.
class TimetableBegunNote extends ConsumerWidget {
  const TimetableBegunNote({required this.workspaceId, required this.draft, required this.fields, this.held, super.key});

  final String workspaceId;
  final TimetableSheetDraft draft;
  final FormControllers fields;

  /// The entry that is changed; null for a new one.
  final TimetableEntry? held;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calendar = ref.watch(businessCalendarProvider), now = ref.watch(clockProvider).now();
    final today = calendar.dateOf(now), entry = held;
    final facts = (
      entries: {if (entry != null) entry.id: entry},
      services: const <String, String>{},
      capacities: const <String, int>{},
      from: today,
      last: today,
      today: today,
      now: now,
      calendar: calendar,
    );
    // the length is typed: the sentence follows each letter
    return ListenableBuilder(
      listenable: fields['entryDuration'],
      builder: (context, _) {
        final asked = draft.build(fields);
        if (entry == null) {
          final days = draft.weekdays.isEmpty ? {asked.weekday} : draft.weekdays;
          return ClassBegunNote(
            stays: const [],
            calendar: calendar,
            hourOver: hourOverToday([for (final day in days) _onDay(asked, day)], facts),
          );
        }
        final next = calendar.at(today.year, today.month, today.day + 1);
        final sessions = ref.watch(
          sessionPlanWeekProvider((
            workspaceId: workspaceId,
            from: calendar.at(today.year, today.month, today.day),
            to: next,
          )),
        );
        final change = EntryPlanned(asked, entryId: entry.id, expectedRevision: entry.revision);
        return ClassBegunNote(
          // empty-ok: a sentence beside the form; the server decides the same once it is saved
          stays: classesStaying(sessions.value ?? const <PlannedSession>[], [change], facts),
          calendar: calendar,
        );
      },
    );
  }

  /// [entry] on [weekday].
  static TimetableEntryDraft _onDay(TimetableEntryDraft entry, int weekday) => entry.copyWith(
    slot: (
      weekday: weekday,
      startMinute: entry.startMinute,
      durationMinutes: entry.durationMinutes,
      practitionerId: entry.practitionerId,
      roomId: entry.roomId,
    ),
  );
}
