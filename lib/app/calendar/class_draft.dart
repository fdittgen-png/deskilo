// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The draft of the classes, on one line under their calendar: how many classes are published on the days shown, or how many
// changes wait, with the way to look at them and to publish them. The line stands there before anything is read and without
// a change too, so that nothing moves under the hand. In the review a change is taken out again, and one that touches a
// class somebody booked asks what becomes of the booking.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart' show FirstThatFits;

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock.dart';
import '../../core/trace/guarded.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/adaptive/task_choice.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/kit/bottom_action_bar.dart';
import '../../core/ui/kit/kit_metrics.dart';
import '../../features/sessions/domain/class_plan.dart';
import '../../features/sessions/domain/class_stays.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_timetable.dart';
import '../../features/sessions/domain/session_week_copy.dart';
import '../../features/sessions/presentation/class_stays_words.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart'
    show classesOfTodayProvider, sessionPlanReaderProvider, sessionTimetableRepositoryProvider;
import '../../l10n/app_localizations.dart';
import 'class_booked.dart';
import 'class_rooms.dart';
import 'class_words.dart';

class ClassDraftBar extends StatelessWidget {
  const ClassDraftBar({
    required this.changes,
    required this.published,
    required this.onReview,
    required this.onPublish,
    super.key,
  });

  /// How many changes wait; null until the draft is read.
  final int? changes;

  /// How many classes are published on the days shown.
  final int published;
  final VoidCallback onReview;
  final VoidCallback onPublish;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, theme = Theme.of(context), waiting = changes ?? 0;
    final icon = Icon(Icons.edit_calendar_outlined, color: theme.colorScheme.primary);
    final count = Text(
      switch (changes) {
        null => '',
        0 => l10n.sessionPlannerPublishedCount(published),
        _ => l10n.sessionPlannerDraftCount(waiting),
      },
      key: ValueKey(waiting == 0 ? 'planner-published-count' : 'planner-draft-count'),
      style: theme.textTheme.bodyMedium,
    );
    final buttons = [
      TextButton(key: const ValueKey('planner-review'), onPressed: onReview, child: Text(l10n.classDraftReview)),
      const SizedBox(width: AppSpacing.sm),
      FilledButton(
        key: const ValueKey('planner-publish'),
        onPressed: onPublish,
        child: Text(l10n.sessionPlannerPublish),
      ),
    ];
    Widget line({required bool signed}) => Row(
      children: [
        if (signed) ...[icon, const SizedBox(width: AppSpacing.sm)],
        Expanded(child: count),
        if (waiting > 0) ...buttons,
      ],
    );
    return BottomActionBar(
      key: const ValueKey('planner-draft'),
      actions: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: KitMetrics.minTarget),
          child: FirstThatFits(
            children: [
              line(signed: true),
              line(signed: false),
              // no room beside the buttons: they stand under the count
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  count,
                  if (waiting > 0) Wrap(alignment: WrapAlignment.end, children: buttons),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What a person does with the draft after looking at it.
enum DraftAct { publish, discard }

/// Shows the changes of the draft of [workspaceId]; [published] are the classes read, for who booked them.
Future<DraftAct?> reviewClassDraft(
  BuildContext context, {
  required String workspaceId,
  required ClassWords words,
  required List<PlannedSession> published,
  required PlanFacts facts,
}) => showTask<DraftAct>(
  context,
  size: TaskSize.standard,
  builder: (_) => _Review(workspaceId: workspaceId, words: words, published: published, facts: facts),
);

class _Review extends ConsumerWidget {
  const _Review({required this.workspaceId, required this.words, required this.published, required this.facts});

  final String workspaceId;
  final ClassWords words;
  final List<PlannedSession> published;
  final PlanFacts facts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // empty-ok: the review opens on a draft that was read, and closes with its last change
    final changes = ref.watch(sessionPlanDraftProvider(workspaceId)).value?.changes ?? const <PlanChange>[];
    final touching = changesTouchingBooked(published, changes, facts);
    final staying = switch (ref.watch(classesOfTodayProvider(workspaceId))) {
      AsyncData(value: final today) => classesStaying(today, changes, factsOfToday(facts, ref.read(clockProvider).now())),
      // while today is not read nothing is said here: the server names the classes that stay once it has published
      _ => const <int, List<ClassStays>>{},
    };
    return TaskChoice(
      title: l10n.sessionPlannerDraftCount(changes.length),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, change) in changes.indexed) ...[
            ListTile(
              key: ValueKey('planner-change-$i'),
              contentPadding: EdgeInsets.zero,
              leading: Icon(_sign(change)),
              title: Text(words.of(change)),
              subtitle: switch (staying[i]) {
                final left? => ClassStaysLines(_staysWords(l10n, change, left)),
                null => null,
              },
              trailing: IconButton(
                key: ValueKey('planner-change-remove-$i'),
                tooltip: l10n.sessionPlannerRemoveChange,
                icon: const Icon(Icons.close),
                onPressed: () => unawaited(_withdraw(context, ref, i, isLast: changes.length == 1)),
              ),
            ),
            if (touching.contains(i)) ClassBookedQuestion(workspaceId: workspaceId, position: i, change: change),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('planner-discard'),
          onPressed: changes.isEmpty ? null : () => Navigator.of(context).pop(DraftAct.discard),
          child: Text(l10n.sessionPlannerDiscard),
        ),
        TextButton(
          key: const ValueKey('planner-review-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('planner-review-publish'),
          onPressed: changes.isEmpty ? null : () => Navigator.of(context).pop(DraftAct.publish),
          child: Text(l10n.sessionPlannerPublish),
        ),
      ],
    );
  }

  /// What of [change] stays as it is. One date alone is refused instead, so the words are those of the refusal.
  List<String> _staysWords(AppLocalizations l10n, PlanChange change, List<ClassStays> staying) => [
    for (final one in staying)
      switch ((change, one.reason)) {
        (DatePlanned(), StaysReason.hasBegun) => l10n.refusalSessionClassBegun,
        (DatePlanned(), StaysReason.hourOver) => l10n.refusalSessionHourOver,
        (EntryPlanned(), _) => classStaysWords(l10n, words.format, facts.calendar, one),
      },
  ];

  static IconData _sign(PlanChange change) => switch (change) {
    PlanChange(removes: true) => Icons.event_busy_outlined,
    EntryPlanned(entryId: null) => Icons.add_circle_outline,
    EntryPlanned() => Icons.event_repeat_outlined,
    DatePlanned() => Icons.edit_calendar_outlined,
  };

  Future<void> _withdraw(BuildContext context, WidgetRef ref, int position, {required bool isLast}) async {
    final outcome = await ref.read(sessionPlanCommandsProvider).withdraw(workspaceId, position);
    ref.invalidate(sessionPlanDraftProvider(workspaceId));
    if (!context.mounted) return;
    if (outcome.refusal case final refusal?) {
      AppSnack.error(context, planRefusalWords(context.l10n, refusal));
    } else if (isLast) {
      Navigator.of(context).pop();
    }
  }
}

/// Whether one of [changes] leaves a class of today as it is: it has begun, or its new hour is over. The review says it,
/// so a draft that does is looked at before it is published.
Future<bool> leavesClassesOfToday(
  WidgetRef ref,
  String workspaceId,
  List<PlanChange> changes,
  PlanFacts facts,
) async {
  final now = ref.read(clockProvider).now();
  final today = await guardRead<List<PlannedSession>>(
    domain: 'sessions',
    message: 'the classes of today could not be read before publishing',
    read: () => ref.read(classesOfTodayProvider(workspaceId).future),
    fallback: (_) => const [], // empty-ok: the server names the classes that stay in its answer
  );
  return classesStaying(today, changes, factsOfToday(facts, now)).isNotEmpty;
}

/// Takes every one of [changes] out of the draft. What was thrown away can be fetched back for as long as the page says so.
Future<void> discardClassDraft(
  BuildContext context,
  WidgetRef ref,
  String workspaceId,
  List<PlanChange> changes,
) async {
  final l10n = context.l10n, commands = ref.read(sessionPlanCommandsProvider);
  final container = ProviderScope.containerOf(context, listen: false);
  void show(PublishRefusal? refusal) {
    container.invalidate(sessionPlanDraftProvider(workspaceId));
    if (refusal != null && context.mounted) AppSnack.error(context, planRefusalWords(l10n, refusal));
  }

  final (:draft, :refusal) = await commands.discard(workspaceId);
  show(refusal);
  if (refusal != null || !context.mounted) return;
  AppSnack.info(
    context,
    l10n.sessionPlannerDraftEmpty,
    undo: true,
    action: SnackBarAction(
      label: l10n.shortcutUndo,
      onPressed: () async => show((await commands.replace(workspaceId, draft, changes)).refusal),
    ),
  );
}

/// What copying the week before reads: its instants ([from] to [to]), the timetable, and the business's clock.
typedef WeekToCopy = ({DateTime from, DateTime to, List<TimetableEntry> entries, WallOf wall});

/// The classes of the week before that the timetable does not bring back by itself, added to the draft in one save.
Future<void> copyClassWeek(BuildContext context, WidgetRef ref, String workspaceId, WeekToCopy week) async {
  final l10n = context.l10n;
  final timetable = ref.read(sessionTimetableRepositoryProvider);
  final List<EntryPlanned> copies;
  try {
    copies = await copyWeekAsLed(
      sessions: await ref.read(sessionPlanReaderProvider).sessions(workspaceId, from: week.from, to: week.to),
      entries: week.entries,
      wall: week.wall,
      leadersOf: (entryId, on) => timetable.leadersOf(workspaceId, entryId, on: on),
    );
  } on Object catch (e, st) {
    TraceLogger.instance.warn('sessions', 'the week before could not be read to copy', error: e, stackTrace: st);
    if (context.mounted) AppSnack.error(context, planRefusalWords(l10n, null));
    return;
  }
  // a copy on a room held for somebody else is left out and counted: the server would leave it out in silence
  final held = await changesOnHeldRooms(ref, workspaceId, copies);
  final free = [
    for (final copy in copies)
      if (!held.contains(copy)) copy,
  ];
  if (free.isEmpty) {
    if (context.mounted) {
      AppSnack.info(context, held.isEmpty ? l10n.sessionPlannerNothingToCopy : l10n.sessionRoomCopyHeld(held.length));
    }
    return;
  }
  final outcome = await ref.read(sessionPlanCommandsProvider).planAll(workspaceId, free);
  ref.invalidate(sessionPlanDraftProvider(workspaceId));
  if (!context.mounted) return;
  if (outcome.refusal case final refusal?) {
    AppSnack.error(context, planRefusalWords(l10n, refusal));
  } else {
    AppSnack.success(
      context,
      [l10n.sessionPlannerCopied(free.length), if (held.isNotEmpty) l10n.sessionRoomCopyHeld(held.length)].join(' '),
    );
  }
}
