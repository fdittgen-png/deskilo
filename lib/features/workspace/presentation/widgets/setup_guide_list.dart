// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide as one list: the first goal of the business with the one or
// two steps before it, then everything that can wait, then what is done. The
// narrow page and the wide window draw this same list.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/demo/presentation/demo_setup_card.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/from_file_page.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/setup_step_actions.dart';
import '../../domain/setup_guide_plan.dart';
import '../../domain/setup_status.dart';
import '../../providers/business_kind_providers.dart';
import '../../providers/kept_setup_steps.dart';
import '../../providers/local_setup_providers.dart';
import '../../providers/workspace_providers.dart';
import '../setup_step_words.dart';
import 'sample_data_card.dart';
import 'setup_advanced_settings.dart';
import 'setup_goal_answer_line.dart';
import 'setup_goal_happened.dart';
import 'setup_goal_question.dart';
import 'setup_guide_rows.dart';
import 'setup_no_invoicing_banner.dart';
import 'setup_return_bar.dart';

/// How the list stands beside the open page on a wide window.
class SetupListBeside {
  const SetupListBeside({required this.open, required this.onOpen, required this.readyShown});

  /// The page open beside the list, by its address under `/setup`.
  final String? open;

  /// Opens a page by its address under `/setup`.
  final ValueChanged<String> onOpen;

  /// Whether the page beside the list is the ready card, which the list then
  /// leaves out.
  final bool readyShown;
}

/// The setup guide's list, with its own reading, failure and retry. The live updates do not say that a quote was sent or time
/// was recorded, so the list reads the guide again whenever it is shown.
class SetupGuideList extends ConsumerStatefulWidget {
  const SetupGuideList({super.key, this.beside});

  /// Null on a narrow window, where a step opens as a page of its own.
  final SetupListBeside? beside;

  @override
  ConsumerState<SetupGuideList> createState() => _SetupGuideListState();
}

class _SetupGuideListState extends ConsumerState<SetupGuideList> {
  /// Whether another page or a sheet lies over this one.
  bool _away = false;

  /// The goals this page has shown as still ahead.
  final Set<SetupGoal> _ahead = {};

  /// The goal at [status] to say that it has happened: one the owner chose, or one that was still ahead when this page was
  /// opened. Null for a business that never chose and had done its first thing before.
  SetupGoal? _happened(SetupStatus status) {
    final goal = status.firstGoal;
    if (goal == null) return null;
    if (!goal.reached) {
      _ahead.add(goal.goal);
      return null;
    }
    final choices = status.goalChoices;
    return choices.goals.isNotEmpty && (choices.chosen || _ahead.contains(goal.goal)) ? goal.goal : null;
  }

  /// Reads again what a banner elsewhere has kept since it was read.
  @override
  void initState() {
    super.initState();
    final workspaceId = ref.read(currentWorkspaceProvider).settled?.id;
    if (workspaceId == null) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final kept = workspaceSetupStatusProvider(workspaceId);
    if (container.exists(kept) && !container.read(kept).isLoading) _afterFrame(workspaceId);
  }

  /// Reads the guide again once its page is on top again: what was done on the page over it answers nothing.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.isCurrentOf(context) ?? true;
    final workspaceId = ref.read(currentWorkspaceProvider).settled?.id;
    if (current && _away && workspaceId != null) _afterFrame(workspaceId);
    _away = !current;
  }

  /// Reads the guide of [workspaceId] again after this frame, in which nothing may be marked as changed.
  void _afterFrame(String workspaceId) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) ref.invalidate(workspaceSetupStatusProvider(workspaceId));
  });

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(currentWorkspaceProvider);
    void again() => ref.invalidate(currentWorkspaceProvider);
    return switch (workspace) {
      AsyncData(:final value?) => _read(value.id),
      AsyncError(:final error) => _Unavailable(
        child: ReadFailureBanner(
          key: const ValueKey('setup-guide-workspace-unavailable'),
          error: error,
          onRetry: again,
        ),
      ),
      AsyncData() => _Unavailable(
        child: InlineBanner(
          key: const ValueKey('setup-guide-workspace-unavailable'),
          icon: Icons.cloud_off_outlined,
          text: context.l10n.setupGuideUnavailable,
          actionLabel: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
          onAction: again,
        ),
      ),
      _ => const LoadingView(),
    };
  }

  /// The list of the business [workspaceId], or why it cannot be read.
  Widget _read(String workspaceId) {
    Future<void> reload() async => ref.invalidate(workspaceSetupStatusProvider(workspaceId));
    return switch (ref.watch(visibleSetupStatusProvider(workspaceId))) {
      AsyncData(:final value) => _GuideList(
        workspaceId: workspaceId,
        status: value,
        plan: SetupGuidePlan.of(value),
        happened: _happened(value),
        reload: reload,
        beside: widget.beside,
      ),
      AsyncError(:final error) => _Unavailable(
        child: SetupReadFailed(
          bannerKey: const ValueKey('setup-guide-unavailable'),
          error: error,
          onRetry: reload,
        ),
      ),
      _ => const LoadingView(),
    };
  }
}

/// The place of a banner that says why there is no list.
class _Unavailable extends StatelessWidget {
  const _Unavailable({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ListView(padding: AppSpacing.mdAll, children: [child]);
}

/// The list once the status is read.
class _GuideList extends ConsumerWidget {
  const _GuideList({
    required this.workspaceId,
    required this.status,
    required this.plan,
    required this.happened,
    required this.reload,
    required this.beside,
  });

  final String workspaceId;
  final SetupStatus status;
  final SetupGuidePlan plan;

  /// The goal to say that it has happened; null for nothing to say.
  final SetupGoal? happened;

  /// Reads the guide again.
  final Future<void> Function() reload;
  final SetupListBeside? beside;

  /// The widest a line of the list gets on a tablet.
  static const double _maxWidth = 640;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final next = plan.next;
    final goal = plan.goal;
    return RefreshIndicator(
      onRefresh: reload,
      // Built whole: Tab walks rows that stay, not ones a lazy list drops as it scrolls.
      child: SingleChildScrollView(
        key: const ValueKey('setup-guide-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.mdAll,
        child: Center(
          child: ConstrainedBox(
            // content-fit: a step's line and its button stay in one glance
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (beside != null) _PaneTitle(text: l10n.setupGuideTitle),
                SetupGoalQuestion(workspaceId: workspaceId, status: status),
                if (happened case final goal?)
                  SetupGoalHappened(workspaceId: workspaceId, goal: goal, next: status.goalChoices.next),
                if (goal != null) SetupGoalHeading(goal: goal),
                if (_answerAbove case final answer?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: SetupGoalAnswerLine(workspaceId: workspaceId, goal: goal!.goal, answer: answer),
                  ),
                if (next != null)
                  SetupNextCard(
                    step: next,
                    missing: switch (goal?.can) {
                      final answer? when plan.repairs != null => setupGoalAnswerWords(l10n, goal!.goal, answer),
                      _ => null,
                    },
                    neededFor: plan.waitsForNext,
                    selected: beside?.open == 'step/${next.step}',
                    onOpen: () => _open(context, next),
                    onKeep: () => _act(context, ref, next),
                  ),
                if (goal != null && plan.ready && !(beside?.readyShown ?? false))
                  SetupReadyCard(workspaceId: workspaceId, goal: goal),
                for (final s in plan.othersOfGoal) _row(context, ref, s),
                _fold(context, ref, (
                  id: 'later',
                  open: goal == null,
                  title: l10n.setupGuideAfterGoal,
                  steps: plan.later,
                )),
                _fold(context, ref, (id: 'done', open: false, title: l10n.setupGuideDone, steps: plan.done)),
                const SizedBox(height: AppSpacing.sm),
                _FromFileRow(reload: reload),
                for (final (page, icon, label) in [
                  (Routes.setupLevels, Icons.tune_outlined, l10n.setupLevelsTitle),
                  (Routes.setupLaunch, Icons.fact_check_outlined, l10n.setupCheckAndGoLive),
                ])
                  ListTile(
                    key: ValueKey('setup-guide-${_addressOf(page)}'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    leading: Icon(icon),
                    title: Text(label),
                    selected: beside?.open == _addressOf(page),
                    onTap: () => _openPage(context, page),
                  ),
                SetupNoInvoicingBanner(reload: reload),
                SampleDataCard(workspaceId: workspaceId),
                const DemoSetupCard(),
                const SetupAdvancedSettings(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// What is said about the goal above the card of the step to do now: nothing
  /// where that step repairs what is missing, since its card says it, and
  /// nothing without such a step, since the last card does.
  SetupGoalAnswer? get _answerAbove => plan.next == null || plan.repairs != null ? null : plan.goal?.can;

  /// One step as a row, with what it offers.
  Widget _row(BuildContext context, WidgetRef ref, SetupStepStatus step) => SetupStepRow(
    step: step,
    kept: ref.watch(keptSetupStepsProvider).contains((workspaceId, step.step)),
    selected: beside?.open == 'step/${step.step}',
    onOpen: () => _open(context, step),
    onAct: () => _act(context, ref, step),
  );

  /// A folded group; nothing when it holds no step. Without a goal ahead the
  /// steps that can wait are what is left, so they stand open.
  Widget _fold(
    BuildContext context,
    WidgetRef ref,
    ({String id, bool open, String title, List<SetupStepStatus> steps}) group,
  ) {
    if (group.steps.isEmpty) return const SizedBox.shrink();
    return KeyedSubtree(
      // a tile reads whether it starts open once: reaching the goal makes a new one
      key: ValueKey('setup-guide-${group.id}-${group.open}'),
      child: ExpansionTile(
        key: ValueKey('setup-guide-${group.id}'),
        initiallyExpanded: group.open,
        tilePadding: EdgeInsets.zero,
        shape: const Border(),
        title: Text(context.l10n.valueInParens(group.title, '${group.steps.length}')),
        children: [for (final s in group.steps) _row(context, ref, s)],
      ),
    );
  }

  /// Keeps, marks or takes back [step], as it offers, and reads the guide again.
  Future<void> _act(BuildContext context, WidgetRef ref, SetupStepStatus step) async {
    final actions = ref.read(setupStepActionsProvider);
    final keptSteps = ref.read(keptSetupStepsProvider.notifier);
    final kept = ref.read(keptSetupStepsProvider).contains((workspaceId, step.step));
    final offer = SetupStepActions.offerFor(step, kept: kept);
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'setup step action failed',
      errorText: context.l10n.readinessSetAsideFailed,
      action: () async {
        await actions.run(workspaceId, step, kept: kept);
        keptSteps.mark(workspaceId, step.step, kept: offer == SetupStepOffer.keep);
      },
    );
    if (context.mounted) await reload();
  }

  /// Opens [step]: beside the list, or as a page of its own that carries the
  /// way back to the guide.
  Future<void> _open(BuildContext context, SetupStepStatus step) async {
    if (beside case final pane?) return pane.onOpen('step/${step.step}');
    final container = ProviderScope.containerOf(context, listen: false);
    await openStepScreen(container, GoRouter.of(context), step: step.step, route: step.route);
  }

  /// The address of [page] under the guide: `launch` for `/setup/launch`.
  static String _addressOf(String page) => page.substring('${Routes.setup}/'.length);

  /// Opens [page], one of the guide's own: beside the list, or over it.
  Future<void> _openPage(BuildContext context, String page) async {
    if (beside case final pane?) return pane.onOpen(_addressOf(page));
    await context.push(page);
    if (context.mounted) await reload();
  }
}

/// The way to the page that brings records from a file, for whoever may bring any. It is no step: nothing is counted or
/// ticked here.
class _FromFileRow extends ConsumerWidget {
  const _FromFileRow({required this.reload});

  /// Reads the guide again.
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(fromFilePageProvider(FromFile.anything));
    if (page == null) return const SizedBox.shrink();
    return ListTile(
      key: const ValueKey('setup-guide-from-file'),
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      leading: const Icon(Icons.upload_file_outlined),
      title: Text(context.l10n.setupGuideFromFile),
      subtitle: Text(context.l10n.featureDataTakeOnTitle),
      // over the guide on a wide window too: the page is none of the guide's own
      onTap: () async {
        await context.push(page);
        if (context.mounted) await reload();
      },
    );
  }
}

/// The guide's name over the list on a wide window, which has no page bar.
class _PaneTitle extends StatelessWidget {
  const _PaneTitle({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleLarge)),
  );
}
