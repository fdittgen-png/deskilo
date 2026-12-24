// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a hand is asked after it dropped a class, whether only this date changes or every one from it, and before it calls
// off a class somebody booked. Each answer says what becomes of who booked.
import 'package:flutter/material.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/adaptive/task_choice.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/open_modal.dart';
import '../../features/sessions/domain/class_in_hand.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_date_statement.dart';
import 'class_words.dart';

/// The draft with the class in [hand] given as [at]: on its date or every week from it, as the person says; null when they
/// close the question. Nothing is asked where there is nothing to choose.
Future<List<PlanChange>?> askHowFar(BuildContext context, ClassInHand hand, DateStand at, ClassWords words) async {
  final weekly = hand.weekly(at);
  if (weekly == null) return hand.once(at);
  final l10n = context.l10n, day = words.date(hand.at.day);
  return showTask<List<PlanChange>>(
    context,
    size: TaskSize.short,
    builder: (task) => TaskChoice(
      title: l10n.calendarAskMoveTitle,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.labelWithValue(hand.session.serviceName, '${words.date(at.day)} ${words.clock(at.minute)}')),
          const SizedBox(height: AppSpacing.sm),
          _HowFar(
            key: const ValueKey('class-once'),
            icon: Icons.event_outlined,
            title: l10n.classOnce(day),
            note: words.booked(hand, at, weekly: false),
            onTap: () => Navigator.of(task).pop(hand.once(at)),
          ),
          _HowFar(
            key: const ValueKey('class-weekly'),
            icon: Icons.event_repeat_outlined,
            title: l10n.classWeekly(day),
            note: words.booked(hand, at, weekly: true),
            onTap: () => Navigator.of(task).pop(weekly),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('class-how-far-cancel'),
          onPressed: () => Navigator.of(task).pop(),
          child: Text(MaterialLocalizations.of(task).cancelButtonLabel),
        ),
      ],
    ),
  );
}

/// One of the two answers, with what becomes of who booked under it.
class _HowFar extends StatelessWidget {
  const _HowFar({required this.icon, required this.title, required this.note, required this.onTap, super.key});

  final IconData icon;
  final String title;
  final String note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title),
    subtitle: note.isEmpty ? null : Text(note),
    onTap: onTap,
  );
}

/// Whether a class somebody booked is called off: asked, since each of them is paid back.
Future<bool> askCallOff(BuildContext context, ClassInHand hand, ClassWords words) async {
  final l10n = context.l10n, session = hand.session;
  if (session.booked == 0) return true;
  return await showAppDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(l10n.classCancelTitle(session.serviceName, words.date(hand.at.day))),
          content: Text(l10n.classCancelBooked(session.booked)),
          actions: [
            TextButton(
              key: const ValueKey('class-cancel-back'),
              onPressed: () => Navigator.of(dialog).pop(false),
              child: Text(MaterialLocalizations.of(dialog).closeButtonLabel),
            ),
            FilledButton(
              key: const ValueKey('class-cancel-go'),
              onPressed: () => Navigator.of(dialog).pop(true),
              child: Text(l10n.sessionPlannerCancelDate),
            ),
          ],
        ),
      ) ??
      false;
}
