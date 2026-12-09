// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- after Publish, the booked dates the publication kept as they were (1131): somebody booked them,
// so they keep their old time, room and practitioner. Each is named by its service, its day and its time on the
// business's clock, in the order they start; the owner changes them one by one if they should move too.
import 'package:flutter/material.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/open_modal.dart';
import '../../features/sessions/domain/session_change_set.dart';
import 'desk_planner_edits.dart' show PlanChangeWords;

/// The booked sessions [kept] listed, read on [calendar]; nothing is shown when there are none.
Future<void> showKeptSessions(
  BuildContext context, {
  required List<KeptSession> kept,
  required WorkspaceCalendar calendar,
  required PlanChangeWords words,
}) async {
  if (kept.isEmpty) return;
  final l10n = context.l10n;
  await showAppDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('planner-kept'),
      scrollable: true,
      title: Text(l10n.sessionPlannerKeptTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.sessionPlannerKeptBody),
          for (final k in kept)
            ListTile(
              key: ValueKey('planner-kept-${k.sessionId}'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_busy_outlined),
              title: Text(words.kept(k, calendar.wall(k.startsAt))),
            ),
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
