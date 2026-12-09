// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reminder queue's result page: what was shared or e-mailed, and what is still open -- a letter shared whose
// level is not on the invoice (Record, never Share again), an e-mail nobody confirmed (the person decides it).
// #4746 -- apart from the screen.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/ui/kit/result_page.dart';
import '../../../application/reminder_queue.dart';
import 'reminder_queue_rules.dart';

class ReminderQueueResult extends StatelessWidget {
  const ReminderQueueResult({
    super.key,
    required this.queue,
    required this.mailText,
    required this.busy,
    required this.actions,
  });

  final ReminderQueue queue;

  /// #3673 — a line's e-mail as the server's row says it, read again.
  final String Function(QueuedReminder line) mailText;

  /// A line is being recorded or decided: the buttons wait.
  final bool busy;

  final ({
    void Function(QueuedReminder line) record,
    void Function(QueuedReminder line) arrived,
    VoidCallback done,
  }) actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final q = queue;
    ResultLine line(QueuedReminder l, String outcome) =>
        (title: l.receivable.customerName, detail: l.receivable.number, outcome: outcome);
    final sent = q.shared.length + q.emailed.length;
    return ResultPage(
      key: const ValueKey('reminder-queue-result'),
      tone: reminderResultTone(unrecorded: q.unrecorded.length, toDecide: q.toDecide.length),
      title: switch (reminderResultTitle(shared: q.shared.length, emailed: q.emailed.length)) {
        ReminderResultTitle.none => l10n.reminderQueueResultNone,
        ReminderResultTitle.shared => l10n.reminderQueueResultTitle(sent),
        ReminderResultTitle.sent => l10n.reminderQueueResultSentTitle(sent),
      },
      subtitle: l10n.reminderQueueResultSubtitle,
      done: [
        for (final l in q.shared) line(l, l10n.reminderQueueShared),
        for (final l in q.emailed) line(l, mailText(l)),
      ],
      notDone: [
        for (final l in q.unrecorded) line(l, l10n.reminderQueueSharedNotRecorded),
        for (final l in q.toDecide) line(l, mailText(l)),
      ],
      notDoneActions: [
        for (final l in q.unrecorded)
          FilledButton.tonal(
            key: ValueKey('reminder-queue-record-${l.invoiceId}'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: busy ? null : () => actions.record(l),
            child: Text(l10n.reminderQueueRecord),
          ),
        for (final l in q.toDecide)
          FilledButton.tonal(
            key: ValueKey('reminder-queue-result-arrived-${l.invoiceId}'),
            onPressed: busy ? null : () => actions.arrived(l),
            child: Text(l10n.purchaseOrderSendArrived),
          ),
      ],
      notDoneHeading: q.toDecide.isEmpty ? l10n.reminderQueueNotRecordedHeading : l10n.reminderQueueStillOpenHeading,
      staysNote: l10n.reminderQueueRecordStays,
      doneLabel: l10n.reminderQueueDone,
      onDone: actions.done,
    );
  }
}
