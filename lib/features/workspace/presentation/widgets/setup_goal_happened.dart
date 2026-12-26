// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The card of the setup guide once the first thing the business wanted to do has happened: that it has, the next goal to
// go on with, and the way to have no goal any more.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/setup_status.dart';
import '../../providers/local_setup_providers.dart';
import '../setup_step_words.dart';
import 'setup_goal_question.dart';

/// Says that [goal] has happened and offers [next]. It opens nothing by itself: a press stores what comes next, and the
/// guide shows it.
class SetupGoalHappened extends ConsumerStatefulWidget {
  const SetupGoalHappened({required this.workspaceId, required this.goal, required this.next, super.key});

  final String workspaceId;

  /// The goal that has happened.
  final SetupGoal goal;

  /// The goal to go on with; null when every one has happened.
  final SetupGoal? next;

  @override
  ConsumerState<SetupGoalHappened> createState() => _SetupGoalHappenedState();
}

class _SetupGoalHappenedState extends ConsumerState<SetupGoalHappened> with SetupGoalStoring {
  /// Whether an answer is on its way.
  bool _writing = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final busy = _writing || ref.watch(workspaceSetupStatusProvider(widget.workspaceId)).isLoading;
    return Card(
      key: const ValueKey('setup-goal-happened'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              container: true,
              // read out when it happens while the guide is open
              liveRegion: true,
              child: Text(setupGoalHappenedWords(l10n, widget.goal), style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                if (widget.next case final next?)
                  FilledButton(
                    key: const ValueKey('setup-goal-next'),
                    onPressed: busy ? null : () => _goOn(next),
                    child: Text(l10n.setupGoalNext(setupGoalName(l10n, next))),
                  ),
                TextButton(
                  key: const ValueKey('setup-goal-nothing-more'),
                  onPressed: busy ? null : () => _goOn(null),
                  child: Text(l10n.setupGoalNothingMore),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Has the guide go on with [goal], or with none.
  Future<void> _goOn(SetupGoal? goal) async {
    setState(() => _writing = true);
    await storeGoal(widget.workspaceId, goal);
    if (mounted) setState(() => _writing = false);
  }
}
