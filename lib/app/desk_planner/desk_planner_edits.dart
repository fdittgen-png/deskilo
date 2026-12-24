// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- what the planner does with a click, a tap, a drop and the keys: each makes one change and hands it
// to the one command (SessionPlanCommands.plan), which adds it to the business's draft. A click on a free time or N opens
// the timetable's own entry form (S2) beside the week; a session tapped opens its date's form (another day, hour, room or
// practitioner, or the date cancelled); a session dropped elsewhere is that date moved. Publish applies the draft whole; a
// refusal names the change it came from, and the person takes that change out or goes back to the draft.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/trace/feature_refusals.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/open_modal.dart';
import '../../features/money/providers/business_day_provider.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_leaders.dart' show DateOwn;
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/presentation/session_timetable_course_fields.dart' show TimetableCourseDraft;
import '../../features/sessions/presentation/session_timetable_fields.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/operation_context_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider;
import '../../l10n/app_localizations.dart';
import 'desk_planner_date_form.dart';
import 'desk_planner_grid.dart' show PlannerActions;
import 'desk_planner_kept.dart';
import 'desk_planner_travel.dart';
import 'planner_room_holds.dart';

export 'desk_planner_date_form.dart' show PlannerWeek;

/// The words of a planned change: what it does to which class, on which day and at what time.
class PlanChangeWords {
  const PlanChangeWords({required this.l10n, required this.format, required this.services, required this.entries});

  final AppLocalizations l10n;
  final AppFormat format;

  /// Service names by id; entries by id (the timetable as read).
  final Map<String, String> services;
  final Map<String, TimetableEntry> entries;

  String _clock(int minute) =>
      format.wallTime(DateTime(2000, 1, 1, minute ~/ Duration.minutesPerHour, minute % Duration.minutesPerHour));

  /// The name of ISO [weekday] (the headers run from the week's first day).
  String _weekday(int weekday) => weekdayHeaders(format)[(weekday - weekStartOf(format) + 7) % 7].full;

  String _date(DateTime d) => format.dates(DateShape.weekdayMonthDay).format(d);

  /// A booked session a publication kept: its service, its day and its time, as the business's clock reads [wall].
  String kept(KeptSession session, DateTime wall) =>
      '${services[session.serviceId] ?? ''} · ${_date(wall)} ${_clock(wall.hour * Duration.minutesPerHour + wall.minute)}';

  String of(PlanChange change) => switch (change) {
    EntryPlanned(:final entry, entryId: null) when entry.copiedFrom != null => l10n.sessionPlannerChangeCopied(
      services[entry.serviceId] ?? '',
      _date(entry.validFrom),
      _clock(entry.startMinute),
    ),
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
    // the people alone: neither another room nor, perhaps, another lead
    DateRestaffed(roomId: null, own: DateOwn(leaders: _?)) => l10n.sessionPlannerChangeLeaders(service, date),
    DateRestaffed() => l10n.sessionPlannerChangeRestaffed(service, date),
    DatePlacesSet(:final own) => l10n.sessionPlannerChangePlaces(service, date, own.capacity ?? 0),
  };
}

/// The planner's edits; each ends in one change of the draft.
abstract final class PlannerEdits {
  /// The words of a refusal: the server's, with the day a clash falls on.
  static String refusalWords(AppLocalizations l10n, PublishRefusal? refusal) {
    final words = FeatureRefusals.wordsFor(l10n, refusal?.code ?? '', refusal?.details) ?? l10n.sessionSaveFailed;
    return switch (refusal?.day) {
      final day? when day.isNotEmpty => l10n.sessionTimetableRefusedOn(words, day),
      _ => words,
    };
  }

  /// [change] added to the draft: the one command drag, form and keys share. A class on a room held for somebody else
  /// stays out. Null when it was added, else why not in words.
  static Future<String?> plan(WidgetRef ref, AppLocalizations l10n, String workspaceId, PlanChange change) async {
    if ((await changesOnHeldRooms(ref, workspaceId, [change])).isNotEmpty) return refusalWords(l10n, heldRoomRefusal);
    final outcome = await ref.read(sessionPlanCommandsProvider).plan(workspaceId, change);
    ref.invalidate(sessionPlanDraftProvider(workspaceId));
    return outcome.refusal == null ? null : refusalWords(l10n, outcome.refusal);
  }

  static Future<void> _planAndSay(BuildContext context, WidgetRef ref, String workspaceId, PlanChange change) async {
    final refused = await plan(ref, context.l10n, workspaceId, change);
    if (refused != null && context.mounted) AppSnack.error(context, refused);
  }

  /// A new weekly class (N, or a click on a free time: its day, its hour and its column taken as given in [at]); true when
  /// it went into the draft.
  static Future<bool> newEntry(BuildContext context, WidgetRef ref, String workspaceId, [NewClassAt? at]) async {
    final l10n = context.l10n;
    final course = TimetableCourseDraft.on(context, ref);
    final DateTime day = at?.day ?? ref.read(businessDayProvider);
    final draft = TimetableSheetDraft.of(null, day, dayStartMinute: timetableDayStart(ref), course: course);
    if (at?.minute case final minute?) draft.startMinute = minute;
    if (at?.roomId case final roomId?) draft.roomId = roomId;
    if (at?.practitionerId case final practitionerId?) draft.practitionerId = practitionerId;
    draft.validUntil = at?.until;
    final fields = FormControllers({'entryDuration': '', 'entryCapacity': '', ...course.texts(null)});
    final format = businessClockFormatOf(context);
    final first = weekStartOf(format);
    final days = [
      for (final (i, h) in weekdayHeaders(format).indexed) (weekday: (first - 1 + i) % 7 + 1, name: h.full),
    ];
    return showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.sessionPlannerNew,
        submitLabel: l10n.sessionPlannerAddToDraft,
        submitKey: const ValueKey('planner-entry-add'),
        onDispose: fields.dispose,
        validate: () => draft.problems(fields, l10n),
        onSubmit: () => plan(ref, l10n, workspaceId, EntryPlanned(draft.build(fields))),
        builder: (context, refresh) => [
          TimetableEntryFields(workspaceId: workspaceId, draft: draft, fields: fields, days: days, refresh: refresh),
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
    if (outcome.published case final published?) {
      ref
        ..invalidate(sessionPlanDraftProvider(workspaceId))
        ..invalidate(sessionTimetableProvider(workspaceId))
        ..invalidate(sessionPlanWeekProvider);
      AppSnack.success(context, l10n.sessionPlannerPublished(published.applied));
      // #3636 -- the booked dates it kept as they were, named
      if (ref.read(readyWorkspaceContextProvider)?.calendar case final calendar?) {
        await showKeptSessions(context, published: published, calendar: calendar, words: words);
      }
      return;
    }
    if (outcome.lost) {
      AppSnack.error(context, l10n.sessionPlannerPublishLost);
      return;
    }
    final refusal = outcome.refusal;
    final position = refusal?.position;
    final named = position != null && position >= 0 && position < draft.changes.length;
    // no refusal for good: with a reason the same draft is published again, and another change may ask in its turn
    if (refusal?.details == travelShortDetail && named && draft.changes[position] is DatePlanned) {
      final reason = await askTravelReason(context, change: words.of(draft.changes[position]));
      if (reason == null) return;
      final (draft: next, refusal: _) = await ref.read(sessionPlanCommandsProvider).goOn(workspaceId, position, reason);
      ref.invalidate(sessionPlanDraftProvider(workspaceId));
      if (next == null || !context.mounted) {
        if (context.mounted) AppSnack.error(context, l10n.sessionPlannerPublishLost);
        return;
      }
      return publish(context, ref, workspaceId, next, words);
    }
    final remove = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('planner-conflict'),
        scrollable: true,
        title: Text(l10n.sessionPlannerConflictTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (named) Text(l10n.sessionPlannerConflictChange('${position + 1}', words.of(draft.changes[position]))),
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

/// Where a new class was clicked: its day, its hour and its room or practitioner; [until] its last day, null for a weekly
/// class without an end.
typedef NewClassAt = ({DateTime day, int minute, String? roomId, String? practitionerId, DateTime? until});

/// One week's editing: a click, a tap and a drop turned into one change of the draft.
class PlannerEditor {
  const PlannerEditor({
    required this.context,
    required this.ref,
    required this.workspaceId,
    required this.week,
    required this.entries,
  });

  final BuildContext context;
  final WidgetRef ref;
  final String workspaceId;
  final PlannerWeek week;

  /// The timetable's entries by id, at the revision read.
  final Map<String, TimetableEntry> entries;

  PlannerActions get actions => PlannerActions(onFreeTap: _newAt, onSessionTap: _open, onDrop: _drop);

  Future<void> _newAt(DateTime day, PlanColumn column, DateTime at) =>
      PlannerEdits.newEntry(context, ref, workspaceId, (
        day: day,
        minute: week.minuteOf(at),
        roomId: week.source == PlanColumnSource.rooms ? column.id : null,
        practitionerId: week.source == PlanColumnSource.practitioners ? column.id : null,
        until: null,
      ));

  /// [session] dropped on [day] at [at] in [column]: its date moved (or only restaffed when it keeps its time).
  Future<void> _drop(PlannedSession session, DateTime day, PlanColumn column, DateTime at) async {
    final entry = entries[session.entryId];
    if (entry == null) return;
    final form = PlannerDateForm.of(session, entry, week)
      ..day = day
      ..minute = week.minuteOf(at);
    if (week.source == PlanColumnSource.rooms && !column.online) form.roomId = column.id;
    if (week.source == PlanColumnSource.practitioners) form.leadBy(column.id ?? session.practitionerId);
    final statement = form.statement();
    if (statement == null) return;
    await PlannerEdits._planAndSay(context, ref, workspaceId, form.planned(statement));
  }

  /// The form of [session]'s date: another day of the week, another hour, room, leaders or places, or the date
  /// cancelled.
  Future<void> _open(PlannedSession session) async {
    final entry = entries[session.entryId];
    if (entry == null) return;
    final l10n = context.l10n;
    final place = week.rooms.where((r) => r.id == session.roomId).firstOrNull?.place;
    final canReserve = ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.placeBooking);
    final router = GoRouter.of(context);
    final form = PlannerDateForm.of(session, entry, week);
    final day = businessClockFormatOf(context).dates(DateShape.weekdayMonthDay).format(form.day);
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.sessionPlannerSessionTitle(session.serviceName, day),
        submitLabel: l10n.sessionPlannerAddToDraft,
        submitKey: const ValueKey('planner-session-add'),
        onDispose: form.fields.dispose,
        validate: () => form.problems(l10n, week.practitioners),
        onSubmit: () async {
          final statement = form.statement();
          return statement == null ? null : PlannerEdits.plan(ref, l10n, workspaceId, form.planned(statement));
        },
        builder: (context, refresh) => [
          if (place != null && canReserve)
            OutlinedButton.icon(
              icon: const Icon(Icons.event_seat_outlined),
              label: Text(l10n.directoryReservationsHeading),
              onPressed: () {
                Navigator.pop(context);
                router.go('/reserve?day=${isoDay(form.sessionDay)}&resource=${place.id}');
              },
            ),
          PlannerDateFields(workspaceId: workspaceId, form: form, week: week, refresh: refresh),
        ],
      ),
    );
  }
}
