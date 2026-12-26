// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first question of the setup guide: what the business wants to do first.
// The kind of the business only suggests a goal; here the owner sees which one
// counts and takes another. A phone opens the goals as a sheet, a wider window
// unfolds them in the card.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/action_stopped.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../application/setup_goal_choosing.dart';
import '../../domain/business_profile.dart';
import '../../domain/known_business_kind.dart';
import '../../domain/setup_first_goal.dart' show suggestedSetupGoal;
import '../../domain/setup_status.dart';
import '../../providers/local_setup_providers.dart';
import '../../providers/settings_providers.dart';
import '../setup_step_words.dart';

/// The question with the goal that counts now and the way to another one; nothing where there is no other, and for a
/// business that has done its first thing without ever choosing one.
class SetupGoalQuestion extends ConsumerStatefulWidget {
  const SetupGoalQuestion({required this.workspaceId, required this.status, super.key});

  final String workspaceId;
  final SetupStatus status;

  /// Whether there is something to ask at [status].
  static bool asks(SetupStatus status) {
    final goal = status.firstGoal;
    if (goal != null && goal.reached && !status.goalChoices.chosen) return false;
    return status.goalChoices.goals.any((g) => g != goal?.goal);
  }

  @override
  ConsumerState<SetupGoalQuestion> createState() => _SetupGoalQuestionState();
}

class _SetupGoalQuestionState extends ConsumerState<SetupGoalQuestion> with SetupGoalStoring {
  /// Whether the goals are unfolded in the card.
  bool _open = false;

  /// Whether a choice is on its way.
  bool _writing = false;

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    if (!SetupGoalQuestion.asks(status)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final inCard = WindowClass.of(context).atLeast(WindowClass.medium);
    final busy = _writing || ref.watch(workspaceSetupStatusProvider(widget.workspaceId)).isLoading;
    final now = switch (status.firstGoal?.goal) {
      final goal? => setupGoalName(l10n, goal),
      null => status.goalChoices.none ? l10n.settingChoiceBusinessFirstGoalNone : null,
    };
    final change = Semantics(
      expanded: inCard ? _open : null,
      child: TextButton(
        key: const ValueKey('setup-goal-change'),
        onPressed: busy ? null : () => inCard ? setState(() => _open = !_open) : _ask(context),
        child: Text(now == null ? l10n.setupGoalChoose : l10n.setupGoalChange),
      ),
    );
    return Card(
      key: const ValueKey('setup-goal-question'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.setupGoalQuestion, style: theme.textTheme.bodyMedium),
                      if (now != null)
                        Semantics(
                          container: true,
                          // another goal is read out once it counts
                          liveRegion: true,
                          child: Text(
                            now,
                            key: const ValueKey('setup-goal-now'),
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                change,
              ],
            ),
            if (inCard && _open) _goals(status, onTake: busy ? null : _choose),
          ],
        ),
      ),
    );
  }

  /// The list of goals at [status].
  Widget _goals(SetupStatus status, {required ValueChanged<SetupGoal>? onTake}) => _GoalList(
    goals: status.goalChoices.goals,
    now: status.firstGoal?.goal,
    suggested: suggestedSetupGoal(
      KnownBusinessKind.fromCode(saidMainKind(ref.read(currentSettingsProvider).settled)),
      status,
    ),
    onTake: onTake,
  );

  /// Opens the goals as a sheet and stores the one that is taken there.
  Future<void> _ask(BuildContext context) async {
    final goal = await showAppSheet<SetupGoal>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => SetupGoalSheet(goals: _goals(widget.status, onTake: (goal) => Navigator.of(sheet).pop(goal))),
    );
    if (goal != null && mounted) await _choose(goal);
  }

  /// Stores [goal]; the list folds once it counts and stays as it was after a refusal.
  Future<void> _choose(SetupGoal goal) async {
    setState(() => _writing = true);
    final done = await storeGoal(widget.workspaceId, goal);
    if (!mounted) return;
    setState(() {
      _writing = false;
      if (done) _open = false;
    });
  }
}

/// How a part of the guide stores the owner's answer to what the business does first.
mixin SetupGoalStoring<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// Stores [goal] as what [workspaceId] does first, null for no goal any more. A refusal is said and answers false.
  Future<bool> storeGoal(String workspaceId, SetupGoal? goal) {
    final l10n = context.l10n;
    return runGuarded(
      context,
      domain: 'workspace',
      message: 'first goal choice failed',
      errorText: l10n.setupGoalChoiceFailed,
      action: () async {
        try {
          await ref.read(setupGoalChoosingProvider)(workspaceId, goal);
        } on SetupGoalOff {
          if (mounted) AppSnack.error(context, l10n.setupGoalChoiceOff);
          throw const ActionStopped('the server does not offer this goal any more');
        }
      },
    );
  }
}

/// The goals under their question, as a phone shows them over the guide.
@visibleForTesting
class SetupGoalSheet extends StatelessWidget {
  const SetupGoalSheet({required this.goals, super.key});

  /// The list with its button.
  final Widget goals;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: AppSpacing.mdAll,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(context.l10n.setupGoalQuestion, style: Theme.of(context).textTheme.titleLarge),
        ),
        goals,
      ],
    ),
  );
}

/// The goals to choose from. The arrow keys move the choice from row to row, so a row only marks its goal and the button
/// under the list takes it.
class _GoalList extends StatefulWidget {
  const _GoalList({required this.goals, required this.now, required this.suggested, required this.onTake});

  final List<SetupGoal> goals;

  /// The goal that counts, marked when the list opens.
  final SetupGoal? now;

  /// The usual one of the kind of business.
  final SetupGoal? suggested;

  /// Takes the marked goal; null while nothing can be taken.
  final ValueChanged<SetupGoal>? onTake;

  @override
  State<_GoalList> createState() => _GoalListState();
}

class _GoalListState extends State<_GoalList> {
  late SetupGoal? _marked = widget.now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final take = widget.onTake;
    final marked = _marked;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioGroup<SetupGoal>(
          key: const ValueKey('setup-goal-choices'),
          groupValue: marked,
          onChanged: (goal) => setState(() => _marked = goal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final goal in widget.goals)
                RadioRow<SetupGoal>(
                  key: ValueKey('setup-goal-choice-${goal.code}'),
                  value: goal,
                  enabled: take != null,
                  title: Text(setupGoalName(l10n, goal)),
                  subtitle: goal == widget.suggested ? Text(l10n.setupGoalSuggested) : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            key: const ValueKey('setup-goal-take'),
            onPressed: take == null || marked == null ? null : () => take(marked),
            child: Text(l10n.setupGoalTake),
          ),
        ),
      ],
    );
  }
}
