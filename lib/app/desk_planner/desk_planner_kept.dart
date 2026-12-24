// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- after Publish, the booked dates the publication kept as they were (1131): somebody booked them,
// so they keep their old time, room and practitioner. Each is named by its service, its day and its time on the
// business's clock, in the order they start; the owner changes them one by one if they should move too.
//
// #3636 (1167) -- and the booked dates it moved with their people, and those it cancelled for them: each person was told
// once, and what paid for a cancelled place came back.
import 'package:flutter/material.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/l10n/lexicon.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/open_modal.dart';
import '../../features/sessions/domain/session_change_set.dart';
import 'desk_planner_edits.dart' show PlanChangeWords;

/// The booked sessions [published] kept, moved and called off, listed and read on [calendar], and whether their people
/// were notified; nothing is shown when there are none.
Future<void> showKeptSessions(
  BuildContext context, {
  required PlanPublished published,
  required WorkspaceCalendar calendar,
  required PlanChangeWords words,
}) async {
  final PlanPublished(:kept, :moved, :calledOff, :notified) = published;
  if (kept.isEmpty && moved.isEmpty && calledOff.isEmpty) return;
  Iterable<Widget> listed(List<KeptSession> sessions, String prefix, IconData icon) => [
    for (final k in sessions)
      ListTile(
        key: ValueKey('$prefix-${k.sessionId}'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(words.kept(k, calendar.wall(k.startsAt))),
      ),
  ];
  final l10n = context.l10n;
  await showAppDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('planner-kept'),
      scrollable: true,
      title: Text(moved.isEmpty && calledOff.isEmpty ? l10n.sessionPlannerKeptTitle : l10n.sessionPlannerBookedTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // #3636 -- with the session notices off, nobody was told
          if (!notified)
            Text(
              Lexicon.kindWord(l10n, 'sessionPlannerBookedNotNotified') ?? l10n.sessionPlannerBookedNotNotified,
              key: const ValueKey('planner-not-notified'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (kept.isNotEmpty) ...[
            Text(l10n.sessionPlannerKeptBody),
            ...listed(kept, 'planner-kept', Icons.event_busy_outlined),
          ],
          if (moved.isNotEmpty) ...[
            Text(l10n.sessionPlannerBookedMovedBody),
            ...listed(moved, 'planner-moved', Icons.edit_calendar_outlined),
          ],
          if (calledOff.isNotEmpty) ...[
            Text(l10n.sessionPlannerBookedCalledOffBody),
            ...listed(calledOff, 'planner-called-off', Icons.event_busy_outlined),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('planner-kept-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    ),
  );
}
