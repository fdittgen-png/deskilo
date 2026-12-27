// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One time a member recorded and one event that is theirs, as the page Time lists them, each with the way to go on with it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../application/member_time_actions.dart';
import '../domain/member_time.dart';
import '../providers/member_time_providers.dart';
import 'member_task_booking.dart';
import 'member_time_form.dart' show memberTimeTables;
import 'member_time_words.dart';
import 'project_entry_card.dart' show confirmEntryRemoval;

/// A [time] of the member with how far it is: one that waits can be taken back, one that came back says why, and can be
/// corrected and sent again or taken out. On any of them the timer goes on with the same work.
class MemberTimeCard extends ConsumerStatefulWidget {
  const MemberTimeCard({
    super.key,
    required this.workspaceId,
    required this.time,
    required this.project,
    required this.onCorrect,
    required this.onContinue,
  });

  final String workspaceId;
  final MemberTime time;

  /// The project it was recorded on; null once the member is not on its team any more.
  final MemberProject? project;

  /// Opens the form on the time.
  final VoidCallback onCorrect;

  /// Starts the timer for the same work; null where the project takes no time any more.
  final VoidCallback? onContinue;

  @override
  ConsumerState<MemberTimeCard> createState() => _MemberTimeCardState();
}

class _MemberTimeCardState extends ConsumerState<MemberTimeCard> {
  bool _busy = false;

  /// Runs [act] once at a time and says a failure. The page is read again whatever came of it: somebody may have decided
  /// meanwhile, and an answer that got lost may have been a yes.
  Future<void> _change(String what, Future<void> Function(MemberTimeActions actions) act) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    try {
      final problem = await guardSave(
        domain: 'projects',
        message: 'member time $what failed',
        action: () => act(ref.read(memberTimeActionsProvider)),
        problem: (e) => memberTimeFailureText(l10n, e),
      );
      if (!mounted) return;
      if (problem != null) AppSnack.error(context, problem);
      await savedTo(ref, memberTimeTables);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Takes the time out once the member agreed.
  Future<void> _remove() async {
    if (!await confirmEntryRemoval(context) || !mounted) return;
    await _change('remove', (actions) => actions.remove(widget.workspaceId, widget.time));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, time = widget.time, project = widget.project;
    final (state, tone) = memberTimeStateText(l10n, time.state);
    return Card(
      key: ValueKey('member-time-${time.id}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            Text(time.label, style: Theme.of(context).textTheme.titleSmall),
            Text(
              memberTimeLine(l10n, appFormatOf(context), ref.watch(businessCalendarProvider), project, time.span),
            ),
            StatusChip(key: ValueKey('member-time-state-${time.id}'), label: state, tone: tone, whole: true),
            if (time.reason case final reason?) Text(l10n.tillDaySessionReason(reason)),
            Wrap(
              children: [
                if (widget.onContinue case final onContinue?)
                  TextButton(
                    key: ValueKey('member-time-continue-${time.id}'),
                    onPressed: onContinue,
                    child: Text(l10n.memberTimerContinue),
                  ),
                if (time.state == MemberTimeState.awaiting)
                  TextButton(
                    key: ValueKey('member-time-withdraw-${time.id}'),
                    onPressed: _busy
                        ? null
                        : () => _change('withdraw', (actions) => actions.withdraw(widget.workspaceId, time)),
                    child: Text(l10n.financesTakeBack),
                  ),
                if (time.state == MemberTimeState.returned) ...[
                  // a project that is closed, or that the member left, takes no time any more
                  if (project != null && project.open)
                    TextButton(
                      key: ValueKey('member-time-correct-${time.id}'),
                      onPressed: _busy ? null : widget.onCorrect,
                      child: Text(l10n.memberTimeCorrect),
                    ),
                  TextButton(
                    key: ValueKey('member-time-remove-${time.id}'),
                    onPressed: _busy ? null : _remove,
                    child: Text(l10n.projectsRemove),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// An event the member is to do, and the day it was done.
class MemberTaskCard extends ConsumerWidget {
  const MemberTaskCard({super.key, required this.task, required this.project, required this.onContinue});

  final MemberTask task;
  final MemberProject? project;

  /// Starts the timer for this event; null where the project takes no time any more.
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, format = appFormatOf(context), done = task.doneOn;
    return Card(
      key: ValueKey('member-task-${task.id}'),
      child: ListTile(
        isThreeLine: onContinue != null || task.booking != null,
        leading: Icon(done == null ? Icons.event_outlined : Icons.event_available_outlined),
        title: Text(task.label),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                memberTimeLine(l10n, format, ref.watch(businessCalendarProvider), project, task.span),
                ?task.place,
                if (done != null) l10n.projectsDoneOn(format.date(DateTime.parse(done))),
              ].join('\n'),
            ),
            if (task.booking case final booking?) MemberTaskBooking(task: task, booking: booking),
            if (onContinue != null)
              TextButton(
                key: ValueKey('member-task-continue-${task.id}'),
                onPressed: onContinue,
                child: Text(l10n.memberTimerContinue),
              ),
          ],
        ),
      ),
    );
  }
}
