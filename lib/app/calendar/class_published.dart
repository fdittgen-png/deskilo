// SPDX-License-Identifier: AGPL-3.0-or-later
//
// After Publish, what did not go the plain way: the booked classes it left as they were, those it moved with their people,
// those it called off for them, the dates it could not give because the room is taken then, and the classes that stay
// because they have begun or their new hour is over. Each is named by its class, its day and its time; nothing is shown
// when there is none.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/l10n/lexicon.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/open_modal.dart';
import '../../features/money/providers/activity_words_provider.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/presentation/class_stays_words.dart';
import 'class_words.dart';

Future<void> showPublished(
  BuildContext context, {
  required PlanPublished published,
  required WorkspaceCalendar calendar,
  required ClassWords words,
  String? workspaceId,
}) async {
  final PlanPublished(:kept, :moved, :calledOff, :notGiven, :staying, :notified) = published;
  if (kept.isEmpty && moved.isEmpty && calledOff.isEmpty && notGiven.isEmpty && staying.isEmpty) return;
  final l10n = context.l10n;
  List<Widget> listed(String name, String title, IconData icon, List<String> lines) => [
    if (lines.isNotEmpty) Text(title),
    for (final (i, line) in lines.indexed)
      ListTile(
        key: ValueKey('planner-$name-$i'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(line),
      ),
  ];
  List<String> told(List<KeptSession> sessions) => [
    for (final session in sessions) words.told(session, calendar.wall(session.startsAt)),
  ];
  await showAppDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      key: const ValueKey('planner-kept'),
      scrollable: true,
      title: Text(switch (published) {
        PlanPublished(moved: [_, ...]) || PlanPublished(calledOff: [_, ...]) => l10n.sessionPlannerBookedTitle,
        PlanPublished(kept: [_, ...]) => l10n.sessionPlannerKeptTitle,
        _ => l10n.classNotGivenTitle,
      }),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // with the notices of the classes off, nobody was told
          if (!notified)
            Consumer(
              builder: (context, ref, _) => Text(
                kindSentence(
                  l10n,
                  key: 'sessionPlannerBookedNotNotified',
                  fallback: l10n.sessionPlannerBookedNotNotified,
                  // classes of several activities are told in the words of the business
                  activity: workspaceId == null
                      ? null
                      : ref.watch(serviceActivityWordsProvider(workspaceId)).ofAll([
                          for (final session in [...kept, ...moved, ...calledOff]) session.serviceId,
                        ]),
                ),
                key: const ValueKey('planner-not-notified'),
                style: TextStyle(color: Theme.of(dialog).colorScheme.error),
              ),
            ),
          ...listed('not-given', l10n.classNotGiven, Icons.event_busy_outlined, [
            for (final date in notGiven) '${words.services[date.serviceId] ?? ''} · ${words.date(date.day)}',
          ]),
          for (final (i, one) in staying.indexed)
            ListTile(
              key: ValueKey('planner-stays-$i'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history_toggle_off_outlined),
              title: Text(l10n.labelWithValue(
                words.services[one.serviceId] ?? '',
                classStaysWords(l10n, words.format, calendar, one),
              )),
            ),
          ...listed('kept', l10n.sessionPlannerKeptBody, Icons.event_busy_outlined, told(kept)),
          ...listed('moved', l10n.sessionPlannerBookedMovedBody, Icons.edit_calendar_outlined, told(moved)),
          ...listed('called-off', l10n.sessionPlannerBookedCalledOffBody, Icons.event_busy_outlined, told(calledOff)),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('planner-kept-close'),
          onPressed: () => Navigator.of(dialog).pop(),
          child: Text(MaterialLocalizations.of(dialog).closeButtonLabel),
        ),
      ],
    ),
  );
}
