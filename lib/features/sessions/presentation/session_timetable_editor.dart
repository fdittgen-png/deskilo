// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the sheet of a timetable entry: the class or the course, who gives it, in which room (none for an online class),
// the day and the time, the duration and the places, the first and the last day, and what the session does on a day the
// clock changes. Saved from the revision read; what the server refused is said in its own words, with the day a clash falls
// on. And the sheet of how many weeks ahead the sessions are made.
import 'dart:convert' show jsonEncode;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart' show AppFormat, DateShape;
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/ids/request_id.dart' show SameIntent;
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/providers/business_day_provider.dart';
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../workspace/providers/operation_context_providers.dart' show readyWorkspaceContextProvider;
import '../application/session_timetable_commands.dart';
import '../domain/session_leader_refusal.dart';
import '../domain/session_timetable.dart';
import '../domain/timetable_field_refusal.dart';
import '../providers/class_whatsapp_place.dart';
import '../providers/session_course_providers.dart' show sessionCoursesProvider;
import '../providers/session_providers.dart';
import 'class_stays_words.dart';
import 'session_timetable_booked_note.dart';
import 'session_timetable_course_fields.dart';
import 'session_timetable_fields.dart';
import 'session_timetable_new_class.dart';

/// Where a new weekly class was drawn: its day and hour, its length where it was drawn and not tapped, and the room or the
/// teacher in whose row.
typedef NewTimetableEntry = ({
  int weekday,
  int startMinute,
  int? minutes,
  String? roomId,
  String? practitionerId,
});

/// What the timetable's page does: the sheet of an entry, a change made by hand, and the weeks ahead.
abstract final class TimetableEditor {
  /// Says the outcome of a save, and reads the timetable again. What a hand did, its board says itself.
  static void _saved(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    TimetableSaved saved, {
    bool byHand = false,
  }) {
    ref
      ..invalidate(sessionTimetableProvider(workspaceId))
      // a class may have made its service and its teacher
      ..invalidate(allServicesProvider)
      ..invalidate(sessionPractitionersProvider(workspaceId))
      // a course is read with its title, its dates and its price as they are now
      ..invalidate(sessionCoursesProvider);
    if (context.mounted) {
      if (!byHand) {
        AppSnack.success(
          context,
          context.l10n.sessionTimetableSaved(saved.made + saved.changed),
        );
      }
      // #4690 -- a class the run did not make, its room's place booked then, is said, never silent
      if (saved.skipped.isNotEmpty) {
        final date = appFormatOf(context).dates(DateShape.date);
        AppSnack.info(
          context,
          context.l10n.sessionTimetableSkipped(saved.skipped.length, saved.skipped.map(date.format).join(', ')),
        );
      }
      // a class that has begun, or whose new hour is over, stays: said also where a hand saved at once
      if (ref.read(readyWorkspaceContextProvider)?.calendar case final calendar? when saved.staying.isNotEmpty) {
        final l10n = context.l10n, format = businessClockFormatOf(context);
        AppSnack.info(context, [for (final one in saved.staying) classStaysWords(l10n, format, calendar, one)].join(' '));
      }
    }
  }

  /// The words of a refusal: the server's, with the day it names.
  static String _refusalWords(
    AppLocalizations l10n,
    TimetableRefusal? refusal,
  ) {
    final words =
        FeatureRefusals.wordsFor(l10n, refusal?.code ?? '', refusal?.details) ??
        l10n.sessionSaveFailed;
    return switch (refusal?.day) {
      // the hint of a course that has more sessions already is their number
      final day? when day.isNotEmpty && int.tryParse(day) == null => l10n.sessionTimetableRefusedOn(
        words,
        day,
      ),
      _ => words,
    };
  }

  /// Beside which field the words of [refusal] belong: the course's own, or who leads the class.
  static FieldErrors _refusedFields(AppLocalizations l10n, TimetableRefusal? refusal) => {
    ...TimetableCourseDraft.refused(refusal, l10n),
    if (SessionLeaderRefusal.of(refusal?.details) case final leaders?
        when leaders.reason != SessionLeaderRefusalReason.placesBooked)
      // with the day a leader is taken elsewhere
      'practitioner': _refusalWords(l10n, refusal)
    else
      ?TimetableFieldRefusal.of(refusal?.details)?.fieldKey: _refusalWords(l10n, refusal),
  };

  /// Saves what the sheet says: a new class with its days in one write, or the entry [held] alone. [intent] keeps the
  /// request of a form that is sent again unchanged.
  static Future<TimetableOutcome> _send(
    WidgetRef ref,
    String workspaceId,
    TimetableSheetDraft draft,
    FormControllers fields,
    TimetableEntry? held,
    SameIntent intent,
  ) {
    final commands = ref.read(sessionTimetableCommandsProvider);
    if (draft.firstClass(fields) case final first?) {
      return commands.saveFirstClass(workspaceId, first, requestId: intent.idFor(jsonEncode(first.toPayload())));
    }
    return commands.saveEntry(workspaceId, draft.build(fields), id: held?.id, revision: held?.revision);
  }

  /// Saves the entry [id] as [draft], over its [revision]: carried elsewhere, made longer, retired or brought back. What
  /// was not saved says why not in words.
  static Future<({TimetableSaved? saved, String? refusal})> change(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    String id,
    TimetableEntryDraft draft, {
    required int revision,
  }) async {
    final l10n = context.l10n;
    final (:saved, :refusal) = await ref
        .read(sessionTimetableCommandsProvider)
        .saveEntry(workspaceId, draft, id: id, revision: revision);
    if (context.mounted) {
      if (saved == null) {
        ref.invalidate(sessionTimetableProvider(workspaceId));
      } else {
        _saved(context, ref, workspaceId, saved, byHand: true);
      }
    }
    return (saved: saved, refusal: saved == null ? _refusalWords(l10n, refusal) : null);
  }

  /// The sheet of how many weeks ahead the sessions are made.
  static Future<void> openWeeks(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    int weeks,
  ) async {
    final l10n = context.l10n;
    final fields = FormControllers({'weeksAhead': '$weeks'});
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.sessionTimetableWeeksLabel,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('session-timetable-weeks-save'),
        onDispose: fields.dispose,
        validate: () => {
          if (int.tryParse(fields.text('weeksAhead')) case final n
              when n == null || n < TimetableLimits.minWeeksAhead || n > TimetableLimits.maxWeeksAhead)
            'weeksAhead': l10n.sessionTimetableWeeksRange('${TimetableLimits.minWeeksAhead}', '${TimetableLimits.maxWeeksAhead}'),
        },
        onSubmit: () async {
          final ok = await ref
              .read(sessionTimetableCommandsProvider)
              .setWeeksAhead(workspaceId, int.parse(fields.text('weeksAhead')));
          ref.invalidate(sessionWeeksAheadProvider(workspaceId));
          return ok ? null : l10n.sessionSaveFailed;
        },
        builder: (context, refresh) => [
          AppTextField(
            key: const ValueKey('session-timetable-weeks-field'),
            controller: fields['weeksAhead'],
            fieldKey: 'weeksAhead',
            label: l10n.sessionTimetableWeeksLabel,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
        ],
      ),
    );
  }

  /// The next day and the hours of [held], as they are told to somebody outside the app.
  static String _nextTime(AppFormat format, TimetableEntry held, DateTime today) {
    final day = nextDayOf(held, today);
    String at(int minutes) => format.wallTime(DateTime.utc(day.year, day.month, day.day, 0, minutes));
    return '${format.dates(DateShape.weekdayDate).format(day)}, ${at(held.startMinute)}–${at(held.startMinute + held.durationMinutes)}';
  }

  /// The sheet of a new entry ([held] null) or of [held]; true when it was saved. A new entry drawn on the board starts
  /// where it was drawn ([at]).
  static Future<bool> open(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    TimetableEntry? held, {
    NewTimetableEntry? at,
  }) async {
    final l10n = context.l10n;
    final today = ref.read(businessDayProvider);
    final format = appFormatOf(context);
    final course = TimetableCourseDraft.on(context, ref);
    final draft = TimetableSheetDraft.of(held, today, dayStartMinute: timetableDayStart(ref), course: course, newClass: NewClassDraft.on(context, ref));
    final intent = SameIntent();
    if (held == null && at != null) {
      draft
        ..weekdays = {at.weekday}
        // a span drawn says its day; a tap and the button only propose one
        ..dayProposed = at.minutes == null
        ..startMinute = at.startMinute
        ..roomId = at.roomId
        ..practitionerId = at.practitionerId ?? '';
    }
    final fields = FormControllers({
      'entryDuration': '${held?.durationMinutes ?? at?.minutes ?? ''}',
      'entryCapacity': held == null ? '' : '${held.capacity}',
      NewClassDraft.nameKey: '',
      NewClassDraft.priceKey: '',
      ...course.texts(held?.course),
    });
    final first = weekStartOf(format);
    final days = [
      for (final (i, h) in weekdayHeaders(format).indexed)
        (weekday: (first - 1 + i) % 7 + 1, name: h.full),
    ];
    TimetableSaved? done;
    TimetableRefusal? refused;
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: held == null
            ? l10n.sessionTimetableNew
            : l10n.sessionTimetableEdit,
        submitLabel: MaterialLocalizations.of(ref.context).saveButtonLabel,
        submitKey: const ValueKey('session-timetable-save'),
        onDispose: fields.dispose,
        validate: () => draft.problems(fields, l10n),
        // a refusal about the course, or about who leads the class, is said beside its field
        refusedFields: () => _refusedFields(l10n, refused),
        onSubmit: () async {
          if (held != null) {
            // saved before the leaders were read, the sheet would name one practitioner where several lead
            draft.readLeaders(
              await ref.read(sessionEntryLeadersProvider((workspaceId: workspaceId, entryId: held.id, on: null)).future),
            );
          }
          final outcome = await _send(ref, workspaceId, draft, fields, held, intent);
          if (outcome.saved case final saved?) {
            done = saved;
            return null;
          }
          refused = outcome.refusal;
          return _refusalWords(l10n, refused);
        },
        builder: (context, refresh) => [
          if (held != null) ...[
            TimetableBookedNote(workspaceId: workspaceId, entryId: held.id),
            ref.watch(classWhatsappPlaceProvider)(
              entryForWhatsapp(
                held,
                when: _nextTime(format, held, today),
                gone: held.retired || (held.validUntil?.isBefore(today) ?? false),
              ),
            ),
          ],
          TimetableEntryFields(
            workspaceId: workspaceId,
            draft: draft,
            fields: fields,
            days: days,
            refresh: refresh,
          ),
          ListenableBuilder(
            listenable: Listenable.merge([fields['entryDuration'], fields['entryCapacity']]),
            builder: (_, _) => TimetableStaysNote(
              workspaceId: workspaceId,
              held: held,
              drafts: [for (final day in draft.weekdays) draft.buildOn(day, fields)],
            ),
          ),
        ],
      ),
    );
    if (done case final saved? when context.mounted) {
      _saved(context, ref, workspaceId, saved);
    }
    return done != null;
  }
}
