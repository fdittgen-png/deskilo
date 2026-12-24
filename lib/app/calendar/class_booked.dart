// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question a change asks when somebody booked the class it touches: the people keep the class as it was, move along
// with it, or are let go and paid back. The answer is kept with the change in the draft and carried out by Publish, all or
// none. A change that takes the class off the timetable keeps or lets go, it never moves.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/form_choice_controls.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../l10n/app_localizations.dart';
import 'class_words.dart';

/// The question under the change at [position] of the draft.
class ClassBookedQuestion extends ConsumerWidget {
  const ClassBookedQuestion({required this.workspaceId, required this.position, required this.change, super.key});

  final String workspaceId;
  final int position;
  final PlanChange change;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, theme = Theme.of(context);
    return Column(
      key: ValueKey('planner-booked-$position'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.sessionPlannerBookedQuestion,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        AppChoiceChips<BookedAnswer>(
          key: ValueKey('planner-booked-choices-$position'),
          choices: [
            for (final answer in BookedAnswer.values)
              if (answer != BookedAnswer.move || !change.removes)
                AppChoice(
                  value: answer,
                  label: _words(l10n, answer),
                  key: ValueKey('planner-booked-$position-${answer.wire}'),
                ),
          ],
          selected: change.booked,
          onSelected: (answer) async {
            final outcome = await ref.read(sessionPlanCommandsProvider).answer(workspaceId, position, answer);
            if (!context.mounted) return;
            ref.invalidate(sessionPlanDraftProvider(workspaceId));
            if (outcome.refusal case final refusal?) AppSnack.error(context, planRefusalWords(l10n, refusal));
          },
        ),
      ],
    );
  }

  static String _words(AppLocalizations l10n, BookedAnswer answer) => switch (answer) {
    BookedAnswer.keep => l10n.sessionPlannerBookedKeep,
    BookedAnswer.move => l10n.sessionPlannerBookedMove,
    BookedAnswer.cancel => l10n.sessionPlannerBookedCancel,
  };
}
