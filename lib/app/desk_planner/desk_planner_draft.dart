// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the draft beside the week: the changes planned, in the order they will be applied, each with its
// words and a way to take it out; Publish applies them all or none, Discard takes them all out. Nothing here reaches
// the timetable, the sessions or anyone who books until Publish. Copy last week adds to it, in one save, each class of the
// week before that the timetable does not bring back by itself.
//
// #4837 -- with no change in the draft, the panel says how many classes are published on the days shown, and apart from it
// that the draft holds no change: a published week never reads as an empty one, and an empty draft never as a published one.
//
// #3636 (1167) -- a change that touches a class somebody booked asks, under its words, what becomes of the people booked.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/kit/skeleton.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_timetable.dart';
import '../../features/sessions/domain/session_week_copy.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart'
    show sessionPlanReaderProvider, sessionTimetableRepositoryProvider;
import 'desk_planner_booked.dart';
import 'desk_planner_edits.dart';
import 'planner_room_holds.dart';

/// The key of the Publish button (the desk's panel and the phone's day).
const Key deskPlannerPublishKey = ValueKey('planner-publish');

/// The draft panel's measures: fits of content, never postures of the window.
abstract final class _Metrics {
  // content-fit: a change's words on two lines beside its remove button
  static const double width = 300;
}

/// What copying the week before reads: its instants ([from] to [to]), the timetable as read, the business's clock.
typedef PlannerCopy = ({DateTime from, DateTime to, List<TimetableEntry> entries, WallOf wall});

/// #4837 -- the classes published on [days] (business dates, by [dayOf]): every session that stands, neither a draft nor
/// cancelled nor expired.
int plannerPublishedOn(List<PlannedSession> sessions, List<DateTime> days, DateTime Function(DateTime instant) dayOf) {
  final shown = days.toSet();
  return sessions.where((s) => _stands.contains(s.state) && shown.contains(dayOf(s.startsAt))).length;
}

const Set<PlannedSessionState> _stands = {PlannedSessionState.scheduled, PlannedSessionState.heldForPayment, PlannedSessionState.completed};

class PlannerDraftPanel extends ConsumerWidget {
  const PlannerDraftPanel({
    required this.workspaceId,
    required this.draft,
    required this.words,
    required this.copy,
    required this.published,
    this.sessions = const [],
    super.key,
  });

  final String workspaceId;
  final SessionChangeSet? draft;
  final PlanChangeWords words;
  final PlannerCopy copy;

  /// #4837 -- the classes published on the days shown ([plannerPublishedOn]).
  final int published;

  /// #3636 -- the sessions read around the week: which changes touch a class somebody booked.
  final List<PlannedSession> sessions;

  /// The classes of the week before that its timetable does not bring back, added to the draft in one save.
  Future<void> _copyLastWeek(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final List<EntryPlanned> copies;
    try {
      final sessions = await ref.read(sessionPlanReaderProvider).sessions(workspaceId, from: copy.from, to: copy.to);
      final timetable = ref.read(sessionTimetableRepositoryProvider);
      copies = await copyWeekAsLed(
        sessions: sessions,
        entries: copy.entries,
        wall: copy.wall,
        leadersOf: (entryId, on) => timetable.leadersOf(workspaceId, entryId, on: on),
      );
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'the week before could not be read to copy', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, PlannerEdits.refusalWords(l10n, null));
      return;
    }
    if (copies.isEmpty) {
      if (context.mounted) AppSnack.info(context, l10n.sessionPlannerNothingToCopy);
      return;
    }
    // a copy on a room held for somebody else is left out and counted: the server would leave it out in silence
    final held = await changesOnHeldRooms(ref, workspaceId, copies);
    final free = [for (final c in copies) if (!held.contains(c)) c];
    if (free.isEmpty) {
      if (context.mounted) AppSnack.info(context, l10n.sessionRoomCopyHeld(held.length));
      return;
    }
    final outcome = await ref.read(sessionPlanCommandsProvider).planAll(workspaceId, free);
    ref.invalidate(sessionPlanDraftProvider(workspaceId));
    if (!context.mounted) return;
    switch (outcome.refusal) {
      case final refusal?:
        AppSnack.error(context, PlannerEdits.refusalWords(l10n, refusal));
      case null:
        AppSnack.success(context, [
          l10n.sessionPlannerCopied(free.length),
          if (held.isNotEmpty) l10n.sessionRoomCopyHeld(held.length),
        ].join(' '));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final changes = draft?.changes ?? const <PlanChange>[];
    final copyButton = OutlinedButton.icon(
      key: const ValueKey('planner-copy-week'),
      icon: const Icon(Icons.copy_all_outlined),
      label: Text(l10n.sessionPlannerCopyWeek),
      onPressed: () => _copyLastWeek(context, ref),
    );
    if (changes.isEmpty) {
      return Material(
        key: const ValueKey('planner-draft'),
        color: theme.colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          child: Row(children: [
            Icon(Icons.edit_calendar_outlined, color: theme.colorScheme.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.sessionPlannerPublishedCount(published), key: const ValueKey('planner-published-count')),
                  Text(
                    l10n.sessionPlannerDraftEmpty,
                    key: const ValueKey('planner-draft-count'),
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            copyButton,
          ]),
        ),
      );
    }
    return Container(
      key: const ValueKey('planner-draft'),
      width: _Metrics.width,
      decoration: BoxDecoration(border: Border(left: BorderSide(color: theme.colorScheme.outlineVariant))),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.invoicingStatusDraft, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            l10n.sessionPlannerDraftCount(changes.length),
            key: const ValueKey('planner-draft-count'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.sm),
          copyButton,
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: ListView(
              children: [
                for (final (i, change) in changes.indexed) ...[
                  ListTile(
                    key: ValueKey('planner-change-$i'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Text('${i + 1}', style: theme.textTheme.labelMedium),
                    title: Text(words.of(change)),
                    trailing: IconButton(
                      key: ValueKey('planner-change-remove-$i'),
                      tooltip: l10n.sessionPlannerRemoveChange,
                      icon: const Icon(Icons.close),
                      onPressed: () async {
                        await ref.read(sessionPlanCommandsProvider).withdraw(workspaceId, i);
                        ref.invalidate(sessionPlanDraftProvider(workspaceId));
                      },
                    ),
                  ),
                  if (plannerTouchesBooked(change, sessions, entries: words.entries, wall: copy.wall))
                    PlannerBookedQuestion(workspaceId: workspaceId, position: i, change: change),
                ],
              ],
            ),
          ),
          FilledButton.icon(
            key: deskPlannerPublishKey,
            icon: const Icon(Icons.publish_outlined),
            label: Text(l10n.sessionPlannerPublish),
            onPressed: switch (draft) {
              final d? when d.changes.isNotEmpty => () => PlannerEdits.publish(context, ref, workspaceId, d, words),
              _ => null,
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          TextButton(
            key: const ValueKey('planner-discard'),
            onPressed: changes.isEmpty
                ? null
                : () async {
                    await ref.read(sessionPlanCommandsProvider).discard(workspaceId);
                    ref.invalidate(sessionPlanDraftProvider(workspaceId));
                  },
            child: Text(l10n.sessionPlannerDiscard),
          ),
        ],
      ),
    );
  }
}

/// The place of the draft's line below the grid while what it says is read: as high as [PlannerDraftPanel] without
/// changes, with nothing to press.
class PlannerDraftWaiting extends StatelessWidget {
  const PlannerDraftWaiting({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const ValueKey('planner-draft-waiting'),
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        child: Row(children: [
          Icon(Icons.edit_calendar_outlined, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSpacing.sm),
          const Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: SkeletonLine())),
          OutlinedButton.icon(
            icon: const Icon(Icons.copy_all_outlined),
            label: Text(context.l10n.sessionPlannerCopyWeek),
            onPressed: null,
          ),
        ]),
      ),
    );
  }
}
