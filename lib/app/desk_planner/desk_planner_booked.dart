// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7, 1167) -- the booked class asks its question. A change of the draft that touches a class somebody
// booked carries what becomes of them: kept as it was, moved with the change (the people keep their place and are told),
// or cancelled (the people are let go, paid back and told). The answer is kept on that change in the draft and sent at
// Publish, all or none. A change that takes the class off the timetable is kept or cancelled, never moved. Moving and
// cancelling always work (decision of 13 Dec); with the session notices off nobody is told, and the list after Publish
// says the members are not notified.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_date_statement.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_timetable.dart';
import '../../features/sessions/domain/session_week_copy.dart' show WallOf;
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../l10n/app_localizations.dart';
import 'desk_planner_edits.dart' show PlannerEdits;

/// Whether [change] touches a class of [sessions] somebody booked: the date it changes, or any date of the entry it
/// changes whole. A new class touches none, and neither do other places or other people beside the lead of one date, as
/// far as [entries] and [wall], the business's clock, tell how the date runs now.
bool plannerTouchesBooked(
  PlanChange change,
  List<PlannedSession> sessions, {
  Map<String, TimetableEntry> entries = const {},
  WallOf? wall,
}) =>
    switch (change) {
      DatePlanned(:final entryId, :final recurrenceDate, :final change) => sessions.any(
        (s) =>
            s.booked > 0 &&
            s.entryId == entryId &&
            s.recurrenceDate == recurrenceDate &&
            _touchesPeople(change, s, entries[entryId], wall),
      ),
      EntryPlanned(entryId: final id?) => sessions.any(
        (s) => s.booked > 0 && s.entryId == id,
      ),
      EntryPlanned() => false,
    };

/// Whether [change] of the date of [session] concerns its people; it does while [entry] or [wall] is not known, unless
/// it changes the places alone.
bool _touchesPeople(DateChange? change, PlannedSession session, TimetableEntry? entry, WallOf? wall) {
  if (entry == null || wall == null) return change is! DatePlacesSet;
  return dateTouchesPeople(
    change,
    entry: entry,
    recurrenceDate: session.recurrenceDate!,
    now: DateStand(
      day: wall.dateOf(session.startsAt),
      minute: wall.minuteOf(session.startsAt),
      practitionerId: session.practitionerId,
      roomId: session.roomId,
    ),
  );
}

/// The words of [answer].
String _bookedAnswerWords(AppLocalizations l10n, BookedAnswer answer) =>
    switch (answer) {
      BookedAnswer.keep => l10n.sessionPlannerBookedKeep,
      BookedAnswer.move => l10n.sessionPlannerBookedMove,
      BookedAnswer.cancel => l10n.sessionPlannerBookedCancel,
    };

/// The answers a change may carry: never move for one that takes its class off the timetable.
@visibleForTesting
List<BookedAnswer> bookedAnswersFor(PlanChange change) => [
  for (final a in BookedAnswer.values)
    if (a != BookedAnswer.move || !change.removes) a,
];

/// The question under the change at [position] of the draft: what becomes of the people booked.
class PlannerBookedQuestion extends ConsumerWidget {
  const PlannerBookedQuestion({
    required this.workspaceId,
    required this.position,
    required this.change,
    super.key,
  });

  final String workspaceId;
  final int position;
  final PlanChange change;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      key: ValueKey('planner-booked-$position'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.sessionPlannerBookedQuestion,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        AppChoiceChips<BookedAnswer>(
          key: ValueKey('planner-booked-choices-$position'),
          choices: [
            for (final a in bookedAnswersFor(change))
              AppChoice(
                value: a,
                label: _bookedAnswerWords(l10n, a),
                key: ValueKey('planner-booked-$position-${a.wire}'),
              ),
          ],
          selected: change.booked,
          onSelected: (answer) async {
            final outcome = await ref
                .read(sessionPlanCommandsProvider)
                .answer(workspaceId, position, answer);
            ref.invalidate(sessionPlanDraftProvider(workspaceId));
            if (outcome.refusal case final refusal? when context.mounted) {
              AppSnack.error(context, PlannerEdits.refusalWords(l10n, refusal));
            }
          },
        ),
      ],
    );
  }
}

/// The question in a date's form: what becomes of the people booked on it ([answer]), as [onChanged] keeps it.
class PlannerBookedFormChoice extends StatelessWidget {
  const PlannerBookedFormChoice({
    required this.answer,
    required this.removes,
    required this.onChanged,
    super.key,
  });

  final BookedAnswer answer;
  final bool removes;
  final ValueChanged<BookedAnswer> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.sessionPlannerBookedQuestion,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        AppChoiceChips<BookedAnswer>(
          key: const ValueKey('planner-session-booked'),
          choices: [
            for (final a in BookedAnswer.values)
              if (a != BookedAnswer.move || !removes)
                AppChoice(
                  value: a,
                  label: _bookedAnswerWords(l10n, a),
                  key: ValueKey('planner-session-booked-${a.wire}'),
                ),
          ],
          selected: removes && answer == BookedAnswer.move
              ? BookedAnswer.keep
              : answer,
          onSelected: onChanged,
        ),
      ],
    );
  }
}
