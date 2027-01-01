// SPDX-License-Identifier: AGPL-3.0-or-later
//
// That a class stays as it is although the timetable changes, with its day and hour: said before the change is saved or
// published, and again with what the server answers.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/operation_context_providers.dart' show readyWorkspaceContextProvider;
import '../domain/class_plan.dart';
import '../domain/class_stays.dart';
import '../domain/session_change_set.dart';
import '../domain/session_timetable.dart';
import '../providers/session_providers.dart';

/// What is said of [staying], its day and hour as the clock of the business has them.
String classStaysWords(AppLocalizations l10n, AppFormat format, WorkspaceCalendar calendar, ClassStays staying) {
  final wall = calendar.wall(staying.startsAt);
  final day = format.dates(DateShape.weekdayMonthDay).format(wall), time = format.wallTime(wall);
  return switch (staying) {
    (sessionId: null, serviceId: _, startsAt: _, reason: _) => l10n.classNoneHourOver(day, time),
    (sessionId: _, serviceId: _, startsAt: _, reason: StaysReason.hasBegun) => l10n.classStaysBegun(day, time),
    (sessionId: _, serviceId: _, startsAt: _, reason: StaysReason.hourOver) => l10n.classStaysHourOver(day, time),
  };
}

/// The lines under a change that say what of it stays; nothing without one.
class ClassStaysLines extends StatelessWidget {
  const ClassStaysLines(this.lines, {super.key});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, line) in lines.indexed)
          Padding(
            key: ValueKey('class-stays-$i'),
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Semantics(
              liveRegion: true,
              child: Text(
                line,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ),
      ],
    );
  }
}

/// In the sheet of an entry: the class of today that saving [drafts] leaves as it is. [held] is the entry changed, null
/// for a new one. Nothing until the classes of today are read, and where they cannot be.
class TimetableStaysNote extends ConsumerWidget {
  const TimetableStaysNote({required this.workspaceId, required this.held, required this.drafts, super.key});

  final String workspaceId;
  final TimetableEntry? held;
  final List<TimetableEntryDraft> drafts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar, held = this.held;
    final today = held == null ? const AsyncData(<PlannedSession>[]) : ref.watch(classesOfTodayProvider(workspaceId));
    if (calendar == null) return const SizedBox.shrink();
    final now = ref.read(clockProvider).now(), day = calendar.dateOf(now);
    final staying = classesStaying(today.value ?? const [], [ // empty-ok: a note only, the server answers it after the save
      for (final draft in drafts) EntryPlanned(draft, entryId: held?.id, expectedRevision: held?.revision),
    ], (
      entries: {?held?.id: ?held},
      services: const {},
      capacities: const {},
      from: day,
      last: day,
      today: day,
      now: now,
      calendar: calendar,
    ));
    final l10n = context.l10n, format = businessClockFormatOf(context);
    return ClassStaysLines([
      for (final one in staying.values.expand((of) => of)) classStaysWords(l10n, format, calendar, one),
    ]);
  }
}
