// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Check the answers and go live. What is ready, each with the steps that are
// its evidence; every answer by group with a Change link; what is public; what
// only the operator can do, to forward; and going live: a real business is live
// and reads what is still open, a test one goes live only when everything is
// ready, the steps that stop it named (how it goes live: go_live_act.dart).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/go_live_way.dart';
import '../../domain/launch_review.dart';
import '../../domain/setup_status.dart';
import '../../domain/setup_step_id.dart';
import '../../domain/workspace.dart';
import '../../providers/business_kind_providers.dart';
import '../../providers/go_live_providers.dart';
import '../../providers/local_setup_providers.dart';
import '../../providers/workspace_providers.dart';
import '../launch_report.dart';
import '../setup_step_values.dart';
import '../setup_step_words.dart';
import '../widgets/feature_missing_needs.dart';
import '../widgets/go_live_act.dart';
import '../widgets/setup_goal_answer_line.dart';

class SetupLaunchScreen extends ConsumerWidget {
  const SetupLaunchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: pageBar(context, title: l10n.setupLaunchTitle),
      body: workspace == null
          ? const LoadingView()
          : _LaunchBody(workspace: workspace),
    );
  }
}

class _LaunchBody extends ConsumerWidget {
  const _LaunchBody({required this.workspace});
  final Workspace workspace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(workspaceSetupStatusProvider(workspace.id));
    Future<void> open(String route) async {
      await context.push(route);
      ref.invalidate(workspaceSetupStatusProvider(workspace.id));
    }

    return switch (status) {
      AsyncData(:final value) => _review(
        context,
        LaunchReview.from(value),
        value,
        open,
      ),
      AsyncError(:final error) => Padding(
        padding: AppSpacing.mdAll,
        child: SetupReadFailed(
          error: error,
          onRetry: () =>
              ref.invalidate(workspaceSetupStatusProvider(workspace.id)),
        ),
      ),
      _ => const LoadingView(),
    };
  }

  /// The step that repairs what the first goal lacks, unless the page names it
  /// among what is left to fix, with a button of its own.
  static SetupStepStatus? _repairOf(SetupStatus status, LaunchReview review) {
    final step = status.repairStep;
    final named = !review.canGoLive && review.blockers.any((s) => s.step == step?.step);
    return named ? null : step;
  }

  Widget _review(
    BuildContext context,
    LaunchReview review,
    SetupStatus status,
    Future<void> Function(String) open,
  ) {
    final l10n = context.l10n;
    final public = status.steps.any(
      (s) => SetupStepId.fromWire(s.step) == SetupStepId.publicPage && s.state == SetupStepState.ready,
    );
    // #4795 slice 6 -- a settings page: going live on top, then the milestones and each group of answers as a
    // section, its name beside its rows at the desk.
    return KeyedSubtree(
      key: const ValueKey('setup-launch-list'),
      child: SectionedPage(
        id: 'setup-launch',
        header: [
          FeatureMissingNeeds(workspace: workspace),
          if (status.firstGoal case SetupFirstGoal(:final goal, :final can?))
            _FirstGoalAnswer(workspaceId: workspace.id, goal: goal, answer: can, repair: _repairOf(status, review)),
          if (!review.canGoLive && status.goal != null)
            _GoalBecause(goal: status.goal!, open: open),
          _GoLive(workspace: workspace, review: review, open: open),
          const FormGap(),
          Text(
            public ? l10n.setupLaunchPublicOn : l10n.setupLaunchPublicOff,
            key: const ValueKey('setup-launch-public'),
          ),
          const FormGap(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey('setup-launch-report'),
              icon: const Icon(Icons.copy),
              label: Text(l10n.setupLaunchReport),
              onPressed: () => _copy(context, launchReportText(l10n, review)),
            ),
          ),
        ],
        sections: [
          PageSection(
            id: 'milestones',
            title: l10n.setupLaunchMilestones,
            children: [
              for (final m in review.milestones) _MilestoneTile(milestone: m),
              if (review.operatorTasks.isNotEmpty) _OperatorTasks(review: review),
            ],
          ),
          PageSection(
            id: 'answers',
            title: l10n.setupLaunchAnswers,
            children: [
              for (final g in review.groups) ...[
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.md,
                    top: AppSpacing.md,
                    end: AppSpacing.md,
                  ),
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.setupLaunchGroup(g.group.name),
                      key: ValueKey('setup-launch-group-${g.group.name}'),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ),
                for (final s in g.steps)
                  _AnswerTile(
                    step: s,
                    actionLabel: l10n.setupLaunchChange,
                    keyPrefix: 'setup-launch-change',
                    open: open,
                  ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _copy(BuildContext context, String text) async {
  final page = AppSnack.pageOf(context);
  final copied = context.l10n.setupLaunchCopied;
  await Clipboard.setData(ClipboardData(text: text));
  if (page.mounted) AppSnack.success(page, copied);
}

/// The first thing the business wants to do, and whether it can be done.
class _FirstGoalAnswer extends StatelessWidget {
  const _FirstGoalAnswer({required this.workspaceId, required this.goal, required this.answer, required this.repair});

  final String workspaceId;
  final SetupGoal goal;
  final SetupGoalAnswer answer;
  final SetupStepStatus? repair;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(setupGoalName(context.l10n, goal), style: Theme.of(context).textTheme.titleMedium),
        SetupGoalAnswerLine(workspaceId: workspaceId, goal: goal, answer: answer, repair: repair),
      ],
    ),
  );
}

/// #3076 — which goal decides what stops opening, and the way to change it.
class _GoalBecause extends StatelessWidget {
  const _GoalBecause({required this.goal, required this.open});

  final SetupMilestoneStatus goal;
  final Future<void> Function(String) open;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      key: const ValueKey('setup-launch-goal'),
      children: [
        Expanded(
          child: Text(
            l10n.setupGoalBecause(l10n.setupMilestoneName(goal.milestone)),
          ),
        ),
        TextButton(
          key: const ValueKey('setup-launch-goal-change'),
          onPressed: () => open('/setup/levels'),
          child: Text(l10n.setupGoalChange),
        ),
      ],
    );
  }
}

/// Going live: the open steps when some are left, the way live of a test business that can go live, and for a real one
/// that it is live, with the way to take over what its test side holds.
class _GoLive extends ConsumerWidget {
  const _GoLive({
    required this.workspace,
    required this.review,
    required this.open,
  });

  final Workspace workspace;
  final LaunchReview review;
  final Future<void> Function(String) open;

  /// Where a business with something left stands. A real one takes bookings and
  /// invoices from its first day, so only a test one reads that it cannot go
  /// live yet.
  String _standing(AppLocalizations l10n) {
    final nothingToName = review.blockers.isEmpty;
    if (workspace.isDevelopment) return nothingToName ? l10n.setupLaunchCannot : l10n.setupLaunchBlockers;
    return nothingToName ? l10n.setupLaunchIsLive : l10n.setupLaunchLiveOpen;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // One that stays a test business is not told what to finish first: it would go live after none of it.
    if (workspace.isDevelopment) {
      if (ref.watch(goLiveWayProvider) case NotLiveByThisPerson(why: NoWayLive.staysTest && final why)) {
        return NoWayLiveLine(why);
      }
      if (review.canGoLive) return GoLiveAct(workspace: workspace);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A real business with nothing left is live already.
        if (review.canGoLive)
          Text(context.l10n.setupLaunchIsLive, key: const ValueKey('setup-launch-state'))
        else
          ..._open(context.l10n),
        TakeOverFromTestSide(workspace: workspace, open: open),
      ],
    );
  }

  /// The banner with the open steps and their way to fix them.
  List<Widget> _open(AppLocalizations l10n) => [
    InlineBanner(
      key: const ValueKey('setup-launch-blocked'),
      icon: workspace.isDevelopment ? Icons.block : Icons.info_outline,
      severity: InlineBannerSeverity.info,
      text: _standing(l10n),
    ),
    for (final s in review.blockers)
      _AnswerTile(
        step: s,
        actionLabel: l10n.setupLaunchFix,
        keyPrefix: 'setup-launch-fix',
        open: open,
      ),
    // #3076 — the owner may open at the nearest milestone reached: the
    // same opening, after the same confirmation, never the default.
    if (review.openableBelowGoal case final reached? when workspace.isDevelopment)
      GoLiveAct(workspace: workspace, onlyWith: l10n.setupMilestoneName(reached.status.milestone)),
  ];
}

class _MilestoneTile extends StatelessWidget {
  const _MilestoneTile({required this.milestone});
  final LaunchMilestone milestone;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final m = milestone.status;
    return ListTile(
      key: ValueKey('setup-launch-milestone-${m.milestone}'),
      leading: Icon(m.reached ? Icons.check_circle : Icons.pending_outlined),
      title: Text(
        l10n.titleDashDetail(
          l10n.setupMilestoneName(m.milestone),
          m.reached
              ? l10n.readinessStateReady
              : l10n.setupGuideProgress(m.ready, m.required),
        ),
      ),
      subtitle: Text(
        milestone.evidence
            .map(
              (s) =>
                  l10n.labelWithValue(
                    l10n.setupStepTitle(s.step),
                    l10n.setupStateName(s.state.name),
                  ),
            )
            .join('\n'),
      ),
    );
  }
}

/// One step the check names: where it stands in the guide's words, and the way to it.
class _AnswerTile extends ConsumerWidget {
  const _AnswerTile({
    required this.step,
    required this.actionLabel,
    required this.keyPrefix,
    required this.open,
  });

  final SetupStepStatus step;
  final String actionLabel;
  final String keyPrefix;
  final Future<void> Function(String) open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ListTile(
      title: Text(l10n.setupStepTitle(step.step)),
      subtitle: Text(
        setupStepWord(
          l10n,
          step,
          hasPlaces: ref.watch(businessShapeProvider).places,
          value: setupStepValueOf(context, ref, step),
        ),
      ),
      trailing: TextButton(
        key: ValueKey('$keyPrefix-${step.step}'),
        onPressed: () => open(step.route),
        child: Text(actionLabel),
      ),
    );
  }
}

class _OperatorTasks extends StatelessWidget {
  const _OperatorTasks({required this.review});
  final LaunchReview review;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = launchOperatorText(l10n, review);
    // In the milestones' card: what only the operator can do, to forward.
    return Padding(
      padding: AppSpacing.mdAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(text, key: const ValueKey('setup-launch-operator')),
          TextButton.icon(
            key: const ValueKey('setup-launch-copy-operator'),
            icon: const Icon(Icons.copy),
            label: Text(l10n.setupLaunchCopyOperator),
            onPressed: () => _copy(context, text),
          ),
        ],
      ),
    );
  }
}
