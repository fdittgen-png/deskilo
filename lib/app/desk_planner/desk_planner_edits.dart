// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- what the planner does with a click, a tap, a drop and the keys: each makes one change and hands it
// to the one command (SessionPlanCommands.plan), which adds it to the business's draft. A click on a free time or N opens
// the timetable's own entry form (S2) beside the week; a session tapped opens its date's form (another day, hour, room or
// practitioner, or the date cancelled); a session dropped elsewhere is that date moved. Publish applies the draft whole; a
// refusal names the change it came from, and the person takes that change out or goes back to the draft.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/trace/feature_refusals.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../core/ui/form_kit.dart';
import '../../features/money/providers/business_day_provider.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/presentation/session_timetable_fields.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../l10n/app_localizations.dart';

/// The words of a planned change: what it does to which class, on which day and at what time.
class PlanChangeWords {
  const PlanChangeWords({required this.l10n, required this.format, required this.services, required this.entries});

  final AppLocalizations l10n;
  final AppFormat format;

  /// Service names by id; entries by id (the timetable as read).
  final Map<String, String> services;
  final Map<String, TimetableEntry> entries;

  String _clock(int minute) =>
      format.time(DateTime(2000, 1, 1, minute ~/ Duration.minutesPerHour, minute % Duration.minutesPerHour));

  /// The name of ISO [weekday] (the headers run from the week's first day).
  String _weekday(int weekday) => weekdayHeaders(format)[(weekday - weekStartOf(format) + 7) % 7].full;

  String _date(DateTime d) => format.dates(DateShape.weekdayMonthDay).format(d);

  String of(PlanChange change) => switch (change) {
    EntryPlanned(:final entry, entryId: null) => l10n.sessionPlannerChangeNew(
      services[entry.serviceId] ?? '',
      _weekday(entry.weekday),
      _clock(entry.startMinute),
    ),
    EntryPlanned(:final entry) => l10n.sessionPlannerChangeEntry(
      services[entry.serviceId] ?? '',
      _weekday(entry.weekday),
      _clock(entry.startMinute),
    ),
    DatePlanned(:final entryId, :final recurrenceDate, :final change) => _date_(
      services[entries[entryId]?.serviceId] ?? '',
      _date(recurrenceDate),
      change,
    ),
  };

  String _date_(String service, String date, DateChange? change) => switch (change) {
    null => l10n.sessionPlannerChangeRestored(service, date),
    DateCancelled() => l10n.sessionPlannerChangeCancelled(service, date),
    DateMoved(date: final to, :final startMinute) => l10n.sessionPlannerChangeMoved(
      service,
      date,
      _date(to),
      _clock(startMinute),
    ),
    DateRestaffed() => l10n.sessionPlannerChangeRestaffed(service, date),
  };
}

/// The planner's edits; each ends in one change of the draft.
abstract final class PlannerEdits {
  /// The words of a refusal: the server's, with the day a clash falls on.
  static String refusalWords(AppLocalizations l10n, PublishRefusal? refusal) {
    final words =
        FeatureRefusals.wordsFor(l10n, refusal?.code ?? '', refusal?.details) ?? l10n.sessionSaveFailed;
    return switch (refusal?.day) {
      final day? when day.isNotEmpty => l10n.sessionTimetableRefusedOn(words, day),
      _ => words,
    };
  }

  /// [change] added to the draft: the one command drag, form and keys share.
  static Future<String?> plan(WidgetRef ref, String workspaceId, PlanChange change) async {
    final outcome = await ref.read(sessionPlanCommandsProvider).plan(workspaceId, change);
    ref.invalidate(sessionPlanDraftProvider(workspaceId));
    return outcome.refusal == null ? null : 'refused';
  }

  static Future<void> _planAndSay(BuildContext context, WidgetRef ref, String workspaceId, PlanChange change) async {
    final outcome = await ref.read(sessionPlanCommandsProvider).plan(workspaceId, change);
    ref.invalidate(sessionPlanDraftProvider(workspaceId));
    if (outcome.refusal case final refusal? when context.mounted) {
      AppSnack.error(context, refusalWords(context.l10n, refusal));
    }
  }

  /// A new weekly class (N, or a click on a free time: its day, its hour and its column taken as given).
  static Future<void> newEntry(
    BuildContext context,
    WidgetRef ref,
    String workspaceId, {
    DateTime? day,
    int? minute,
    String? roomId,
    String? practitionerId,
  }) async {
    final l10n = context.l10n;
    final draft = TimetableSheetDraft.of(null, day ?? ref.read(businessDayProvider));
    if (minute != null) draft.startMinute = minute;
    if (roomId != null) draft.roomId = roomId;
    if (practitionerId != null) draft.practitionerId = practitionerId;
    final fields = FormControllers({'entryDuration': '', 'entryCapacity': ''});
    final format = appFormatOf(context);
    final first = weekStartOf(format);
    final days = [
      for (final (i, h) in weekdayHeaders(format).indexed) (weekday: (first - 1 + i) % 7 + 1, name: h.full),
    ];
    var refused = false;
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: l10n.sessionPlannerNew,
        submitLabel: l10n.sessionPlannerAddToDraft,
        submitKey: const ValueKey('planner-entry-add'),
        onDispose: fields.dispose,
        validate: () => draft.problems(fields, l10n),
        onSubmit: () async {
          refused = await plan(ref, workspaceId, EntryPlanned(draft.build(fields))) != null;
          return refused && context.mounted ? context.l10n.sessionSaveFailed : null;
        },
        builder: (context, refresh) => [
          TimetableEntryFields(workspaceId: workspaceId, draft: draft, fields: fields, days: days, refresh: refresh),
        ],
      ),
    );
  }

  /// [session] dropped on [day] at [minute] in [column]: its date moved (or only restaffed when it keeps its time).
  static Future<void> drop(
    BuildContext context,
    WidgetRef ref,
    String workspaceId, {
    required PlannedSession session,
    required TimetableEntry entry,
    required DateTime day,
    required int minute,
    required PlanColumn column,
    required PlanColumnSource source,
    required int sessionMinute,
    required DateTime sessionDay,
  }) async {
    final roomId = source == PlanColumnSource.rooms && !column.online && column.id != session.roomId ? column.id : null;
    final practitionerId =
        source == PlanColumnSource.practitioners && column.id != session.practitionerId ? column.id : null;
    final sameTime = day == sessionDay && minute == sessionMinute;
    if (sameTime && roomId == null && practitionerId == null) return;
    await _planAndSay(
      context,
      ref,
      workspaceId,
      DatePlanned(
        entryId: entry.id,
        expectedRevision: entry.revision,
        recurrenceDate: session.recurrenceDate!,
        change: sameTime
            ? DateRestaffed(practitionerId: practitionerId, roomId: roomId)
            : DateMoved(date: day, startMinute: minute, practitionerId: practitionerId, roomId: roomId),
      ),
    );
  }

  /// The form of [session]'s date: another day of [days], another hour, room or practitioner, or the date cancelled.
  static Future<void> session(
    BuildContext context,
    WidgetRef ref,
    String workspaceId, {
    required PlannedSession session,
    required TimetableEntry entry,
    required List<DateTime> days,
    required DateTime sessionDay,
    required int sessionMinute,
    required List<SessionRoom> rooms,
    required List<SessionPractitioner> practitioners,
  }) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    var day = sessionDay;
    var minute = sessionMinute;
    var roomId = session.roomId;
    var practitionerId = session.practitionerId;
    var cancel = false;
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: l10n.sessionPlannerSessionTitle(session.serviceName, format.dates(DateShape.weekdayMonthDay).format(sessionDay)),
        submitLabel: l10n.sessionPlannerAddToDraft,
        submitKey: const ValueKey('planner-session-add'),
        onSubmit: () async {
          final moved = day != sessionDay || minute != sessionMinute;
          final staff = (
            room: roomId != session.roomId ? roomId : null,
            practitioner: practitionerId != session.practitionerId ? practitionerId : null,
          );
          final DateChange? change = cancel
              ? const DateCancelled()
              : moved
              ? DateMoved(date: day, startMinute: minute, practitionerId: staff.practitioner, roomId: staff.room)
              : staff.room != null || staff.practitioner != null
              ? DateRestaffed(practitionerId: staff.practitioner, roomId: staff.room)
              : null;
          if (change == null) return null;
          final refused = await plan(
            ref,
            workspaceId,
            DatePlanned(
              entryId: entry.id,
              expectedRevision: entry.revision,
              recurrenceDate: session.recurrenceDate!,
              change: change,
            ),
          );
          return refused != null && context.mounted ? context.l10n.sessionSaveFailed : null;
        },
        builder: (context, refresh) => [
          AppSwitchRow(
            key: const ValueKey('planner-session-cancel'),
            title: l10n.sessionPlannerCancelDate,
            value: cancel,
            onChanged: (v) {
              cancel = v;
              refresh();
            },
          ),
          if (!cancel) ...[
            const FormGap(),
            Text(l10n.sessionTimetableWeekday, style: Theme.of(context).textTheme.titleSmall),
            AppChoiceChips<DateTime>(
              key: const ValueKey('planner-session-days'),
              choices: [
                for (final d in days)
                  AppChoice(
                    value: d,
                    label: format.dates(DateShape.weekdayMonthDay).format(d),
                    key: ValueKey('planner-session-day-${d.day}'),
                  ),
              ],
              selected: day,
              onSelected: (d) {
                day = d;
                refresh();
              },
            ),
            const FormGap(),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('planner-session-starts'),
                icon: const Icon(Icons.schedule_outlined),
                label: Text(
                  l10n.sessionTimetableStarts(
                    MaterialLocalizations.of(context).formatTimeOfDay(
                      TimeOfDay(hour: minute ~/ Duration.minutesPerHour, minute: minute % Duration.minutesPerHour),
                    ),
                  ),
                ),
                onPressed: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay(
                      hour: minute ~/ Duration.minutesPerHour,
                      minute: minute % Duration.minutesPerHour,
                    ),
                  );
                  if (picked == null) return;
                  minute = picked.hour * Duration.minutesPerHour + picked.minute;
                  refresh();
                },
              ),
            ),
            if (session.roomId != null && rooms.isNotEmpty) ...[
              const FormGap(),
              Text(l10n.sessionRoomsTitle, style: Theme.of(context).textTheme.titleSmall),
              AppChoiceChips<String>(
                key: const ValueKey('planner-session-rooms'),
                choices: [
                  for (final r in rooms)
                    if (!r.retired || r.id == session.roomId)
                      AppChoice(value: r.id, label: r.name, key: ValueKey('planner-session-room-${r.id}')),
                ],
                selected: roomId,
                onSelected: (id) {
                  roomId = id;
                  refresh();
                },
              ),
            ],
            const FormGap(),
            Text(l10n.sessionPractitionersTitle, style: Theme.of(context).textTheme.titleSmall),
            AppChoiceChips<String>(
              key: const ValueKey('planner-session-practitioners'),
              choices: [
                for (final p in practitioners)
                  if (!p.retired || p.id == session.practitionerId)
                    AppChoice(value: p.id, label: p.displayName, key: ValueKey('planner-session-practitioner-${p.id}')),
              ],
              selected: practitionerId,
              onSelected: (id) {
                practitionerId = id;
                refresh();
              },
            ),
          ],
        ],
      ),
    );
  }

  /// [draft] published: all its changes or none. A refusal names its change; the person takes it out or goes back.
  static Future<void> publish(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    SessionChangeSet draft,
    PlanChangeWords words,
  ) async {
    final outcome = await ref.read(sessionPlanCommandsProvider).publish(workspaceId, draft);
    if (!context.mounted) return;
    final l10n = context.l10n;
    if (outcome.applied case final applied?) {
      ref
        ..invalidate(sessionPlanDraftProvider(workspaceId))
        ..invalidate(sessionTimetableProvider(workspaceId))
        ..invalidate(sessionPlanWeekProvider);
      AppSnack.success(context, l10n.sessionPlannerPublished(applied));
      return;
    }
    if (outcome.lost) {
      AppSnack.error(context, l10n.sessionPlannerPublishLost);
      return;
    }
    final refusal = outcome.refusal;
    final position = refusal?.position;
    final named = position != null && position >= 0 && position < draft.changes.length;
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('planner-conflict'),
        title: Text(l10n.sessionPlannerConflictTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (named) Text(l10n.sessionPlannerConflictChange(position + 1, words.of(draft.changes[position]))),
            Text(refusalWords(l10n, refusal)),
            Text(l10n.sessionPlannerConflictNothing),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('planner-conflict-back'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.sessionPlannerBackToDraft),
          ),
          if (named)
            FilledButton(
              key: const ValueKey('planner-conflict-remove'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.sessionPlannerRemoveChange),
            ),
        ],
      ),
    );
    if (remove == true && named) {
      await ref.read(sessionPlanCommandsProvider).withdraw(workspaceId, position);
    }
    ref.invalidate(sessionPlanDraftProvider(workspaceId));
  }
}
