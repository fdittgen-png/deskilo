// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is done to the draft of the classes. A hand on the board, the form of a date and the keys change it through one door
// ([ClassEdits.keep]), a new class goes in through its form, and Publish applies the draft whole; a refusal names the
// change it came from, which the person takes out or goes back to.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/open_modal.dart';
import '../../features/money/providers/business_day_provider.dart';
import '../../features/sessions/application/session_plan_commands.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/presentation/class_begun_note.dart';
import '../../features/sessions/presentation/session_timetable_course_fields.dart' show TimetableCourseDraft;
import '../../features/sessions/presentation/session_timetable_fields.dart';
import '../../features/sessions/providers/session_course_providers.dart' show sessionCoursesProvider;
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/providers/operation_context_providers.dart';
import '../../l10n/app_localizations.dart';
import 'class_published.dart';
import 'class_rooms.dart';
import 'class_travel.dart';
import 'class_words.dart';

/// Where a new class was asked for: its day, and what is known already of its hour, its length in [minutes], its room and
/// who gives it; [until] its last day, null for a weekly class without an end.
typedef NewClassAt = ({
  DateTime day,
  int? minute,
  int? minutes,
  String? roomId,
  String? practitionerId,
  DateTime? until,
});

abstract final class ClassEdits {
  /// [next] in place of the draft [seen]. Refused when somebody changed the draft since it was read, and for a class on a
  /// room held for somebody else. Null when it is done, else why not in words.
  static Future<String?> keep(
    WidgetRef ref,
    AppLocalizations l10n,
    String workspaceId,
    SessionChangeSet? seen,
    List<PlanChange> next,
  ) => _changed(ref, l10n, workspaceId, [
    for (final change in next)
      if (seen == null || !seen.changes.contains(change)) change,
  ], (commands) => commands.replace(workspaceId, seen, next));

  /// [change] added to the draft, whatever it holds by now.
  static Future<String?> _add(WidgetRef ref, AppLocalizations l10n, String workspaceId, PlanChange change) =>
      _changed(ref, l10n, workspaceId, [change], (commands) => commands.plan(workspaceId, change));

  static Future<String?> _changed(
    WidgetRef ref,
    AppLocalizations l10n,
    String workspaceId,
    List<PlanChange> added,
    Future<PlanOutcome> Function(SessionPlanCommands commands) save,
  ) async {
    final commands = ref.read(sessionPlanCommandsProvider);
    if ((await changesOnHeldRooms(ref, workspaceId, added)).isNotEmpty) return planRefusalWords(l10n, heldRoomRefusal);
    final refusal = (await save(commands)).refusal;
    if (ref.context.mounted) ref.invalidate(sessionPlanDraftProvider(workspaceId));
    return refusal == null ? null : planRefusalWords(l10n, refusal);
  }

  /// The form of a new weekly class or course, with what [at] knows filled in; true when it went into the draft.
  static Future<bool> newClass(BuildContext context, WidgetRef ref, String workspaceId, [NewClassAt? at]) {
    final l10n = context.l10n, format = businessClockFormatOf(context), first = weekStartOf(format);
    final course = TimetableCourseDraft.on(context, ref);
    final draft = TimetableSheetDraft.of(
      null,
      at?.day ?? ref.read(businessDayProvider),
      dayStartMinute: at?.minute ?? timetableDayStart(ref),
      course: course,
    );
    if (at?.roomId case final roomId?) draft.roomId = roomId;
    if (at?.practitionerId case final practitionerId?) draft.practitionerId = practitionerId;
    draft.validUntil = at?.until;
    final fields = FormControllers({
      'entryDuration': '${at?.minutes ?? ''}',
      'entryCapacity': '',
      ...course.texts(null),
    });
    final days = [
      for (final (i, header) in weekdayHeaders(format).indexed)
        (weekday: (first - 1 + i) % DateTime.daysPerWeek + 1, name: header.full),
    ];
    return showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.sessionPlannerNew,
        submitLabel: l10n.sessionPlannerAddToDraft,
        submitKey: const ValueKey('planner-entry-add'),
        onDispose: fields.dispose,
        validate: () => draft.problems(fields, l10n),
        onSubmit: () => _add(ref, l10n, workspaceId, EntryPlanned(draft.build(fields))),
        builder: (context, refresh) => [
          TimetableEntryFields(workspaceId: workspaceId, draft: draft, fields: fields, days: days, refresh: refresh),
          TimetableBegunNote(workspaceId: workspaceId, draft: draft, fields: fields),
        ],
      ),
    );
  }

  /// [draft] published: all its changes or none. True when it was. A refusal names its change; the person takes it out or
  /// goes back.
  static Future<bool> publish(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    SessionChangeSet draft,
    ClassWords words,
  ) async {
    final l10n = context.l10n, commands = ref.read(sessionPlanCommandsProvider);
    final outcome = await commands.publish(workspaceId, draft);
    if (!context.mounted) return false;
    if (outcome.published case final published?) {
      ref
        ..invalidate(sessionPlanDraftProvider(workspaceId))
        ..invalidate(sessionTimetableProvider(workspaceId))
        ..invalidate(sessionPlanWeekProvider)
        ..invalidate(sessionCoursesProvider);
      AppSnack.success(context, l10n.sessionPlannerPublished(published.applied));
      if (ref.read(readyWorkspaceContextProvider)?.calendar case final calendar?) {
        await showPublished(context, published: published, calendar: calendar, words: words, workspaceId: workspaceId);
      }
      return true;
    }
    if (outcome.lost) {
      AppSnack.error(context, l10n.sessionPlannerPublishLost);
      return false;
    }
    final position = outcome.refusal?.position;
    final change = position == null ? null : draft.changes.elementAtOrNull(position);
    // no refusal for good: with a reason the same draft is published again
    if (change is DatePlanned && outcome.refusal?.details == travelShortDetail) {
      return _goOn(context, ref, workspaceId, draft, position!, words);
    }
    final remove = await _askConflict(context, planRefusalWords(l10n, outcome.refusal), switch (change) {
      final change? => l10n.sessionPlannerConflictChange('${position! + 1}', words.of(change)),
      null => null,
    });
    if (remove) await commands.withdraw(workspaceId, position!);
    if (ref.context.mounted) ref.invalidate(sessionPlanDraftProvider(workspaceId));
    return false;
  }

  /// Asks why the change at [position] goes on although the way to it is short, and publishes [draft] again with that reason;
  /// another change may ask in its turn. Without a reason the draft waits as it was.
  static Future<bool> _goOn(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    SessionChangeSet draft,
    int position,
    ClassWords words,
  ) async {
    final commands = ref.read(sessionPlanCommandsProvider);
    final reason = await askTravelReason(context, change: words.of(draft.changes[position]));
    if (reason == null) return false;
    final next = (await commands.goOn(workspaceId, position, reason)).draft;
    if (ref.context.mounted) ref.invalidate(sessionPlanDraftProvider(workspaceId));
    if (!context.mounted) return false;
    if (next != null) return publish(context, ref, workspaceId, next, words);
    AppSnack.error(context, context.l10n.sessionPlannerPublishLost);
    return false;
  }

  /// Says why nothing was published; true when the person takes the change [named] out of the draft.
  static Future<bool> _askConflict(BuildContext context, String why, String? named) async {
    final l10n = context.l10n;
    return await showAppDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            key: const ValueKey('planner-conflict'),
            scrollable: true,
            title: Text(l10n.sessionPlannerConflictTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [if (named != null) Text(named), Text(why), Text(l10n.sessionPlannerConflictNothing)],
            ),
            actions: [
              TextButton(
                key: const ValueKey('planner-conflict-back'),
                onPressed: () => Navigator.of(dialog).pop(false),
                child: Text(l10n.sessionPlannerBackToDraft),
              ),
              if (named != null)
                FilledButton(
                  key: const ValueKey('planner-conflict-remove'),
                  onPressed: () => Navigator.of(dialog).pop(true),
                  child: Text(l10n.sessionPlannerRemoveChange),
                ),
            ],
          ),
        ) ??
        false;
  }
}
