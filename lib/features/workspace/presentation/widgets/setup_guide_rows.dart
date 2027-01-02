// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pieces of the setup guide's list: the first goal with its counter, the
// card of the step to do now, the card once all is ready, and a step as a row.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/demo/demo_link.dart';
import '../../../../core/demo/presentation/demo_entry_sheet.dart';
import '../../../../core/demo/presentation/demo_environment.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../application/setup_goal_choosing.dart';
import '../../application/setup_step_actions.dart';
import '../../domain/setup_status.dart';
import '../../domain/workspace_feature.dart';
import '../../providers/business_kind_providers.dart';
import '../../providers/overview_new_actions.dart';
import '../../providers/workspace_providers.dart';
import '../setup_step_values.dart';
import '../setup_step_words.dart';
import 'setup_goal_answer_line.dart';

/// The first goal as the heading of the list, and under it the only counter, for a goal that has steps. All steps done is not said over a piece that is
/// still missing: the card below names it, and the two together would contradict each other.
class SetupGoalHeading extends StatelessWidget {
  const SetupGoalHeading({required this.goal, super.key});
  final SetupFirstGoal goal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              setupGoalName(l10n, goal.goal),
              key: const ValueKey('setup-goal-title'),
              style: theme.textTheme.headlineSmall,
            ),
          ),
          if (goal.steps.isNotEmpty && (goal.can is! SetupGoalLacks || goal.done < goal.steps.length))
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                l10n.setupFirstGoalCount(goal.done, goal.steps.length),
                key: const ValueKey('setup-goal-count'),
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }
}

/// What stands behind [step] in the guide's words.
String _line(BuildContext context, WidgetRef ref, SetupStepStatus step) => setupStepLine(
  context.l10n,
  step,
  hasPlaces: ref.watch(businessShapeProvider).places,
  value: setupStepValueOf(context, ref, step),
);

/// The step to do now: what it is about and the button that opens it, or for
/// the usual values a yes and a way to change them. With its page open beside
/// the list it is marked as the chosen one and offers no way to open it. When
/// it repairs what the goal lacks, the card begins with [missing].
class SetupNextCard extends ConsumerWidget {
  const SetupNextCard({
    required this.step,
    required this.neededFor,
    required this.selected,
    required this.onOpen,
    required this.onKeep,
    this.missing,
    super.key,
  });

  final SetupStepStatus step;

  /// What the goal lacks until this step is done, in one sentence.
  final String? missing;

  /// The step of the goal that waits for this one, if it is not itself one.
  final SetupStepStatus? neededFor;

  /// Whether this step's page is the one open beside the list.
  final bool selected;
  final VoidCallback onOpen;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // a yes to the usual values does not bring what is missing
    final usual = missing == null && SetupStepActions.offerFor(step) == SetupStepOffer.keep;
    final waits = setupStepWaitsLine(l10n, step);
    // the example is for who is not in the demo already, and where it is on
    final example =
        DemoEnvironment.maybeOf(context) == null &&
        ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.demoMode);
    final buttons = [
      // the page beside the list has no such answer, so the card keeps it
      if (usual)
        FilledButton(
          key: ValueKey('setup-step-keep-${step.step}'),
          onPressed: onKeep,
          child: Text(l10n.setupValueKeep),
        ),
      if (!selected && usual)
        OutlinedButton(
          key: ValueKey('setup-guide-next-${step.step}'),
          onPressed: onOpen,
          child: Text(l10n.setupValueChange),
        ),
      if (!selected && !usual)
        FilledButton(
          key: ValueKey('setup-guide-next-${step.step}'),
          onPressed: onOpen,
          child: Text(l10n.setupStepContinue),
        ),
      if (!selected && !usual && example)
        TextButton(
          key: ValueKey('setup-guide-demo-${step.step}'),
          onPressed: () => offerDemoEntry(context, ref, link: DemoLink.example(to: step.route)),
          child: Text(l10n.setupGuideTryDemo),
        ),
    ];
    final card = _SetupCard(
      shape: selected
          ? RoundedRectangleBorder(
              borderRadius: AppRadius.mdAll,
              side: BorderSide(color: theme.colorScheme.primary, width: 2),
            )
          : null,
      builder: (context) {
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (missing case final words?) ...[
              Text(words, key: const ValueKey('setup-goal-answer'), style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.sm),
            ],
            Text(l10n.setupStepTitle(step.step), style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            // "Done" beside what is missing would say the opposite
            if (missing == null || !step.settled) Text(_line(context, ref, step)),
            if (neededFor case final then?)
              Text(
                l10n.setupStepNeededFor(l10n.setupStepTitle(then.step)),
                key: const ValueKey('setup-guide-needed-for'),
              ),
            if (waits != null) Text(waits),
            if (buttons.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.xs, children: buttons),
            ],
          ],
        );
      },
    );
    return Semantics(key: const ValueKey('setup-guide-next'), container: true, selected: selected, child: card);
  }
}

/// A card of the guide in the strong colour of what comes next. Its texts and its buttons without a colour of their own
/// take the colour made for that ground: the page's own text colour is light in the dark theme, and so is the card.
class _SetupCard extends StatelessWidget {
  const _SetupCard({required this.builder, this.shape, super.key});

  /// What the card says, built with the colours of the card.
  final WidgetBuilder builder;
  final ShapeBorder? shape;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = theme.colorScheme.onPrimaryContainer;
    final words = ButtonStyle(foregroundColor: WidgetStatePropertyAll(on));
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      color: theme.colorScheme.primaryContainer,
      shape: shape,
      child: Theme(
        data: theme.copyWith(
          textTheme: theme.textTheme.apply(bodyColor: on, displayColor: on),
          textButtonTheme: TextButtonThemeData(style: words.merge(theme.textButtonTheme.style)),
          outlinedButtonTheme: OutlinedButtonThemeData(style: words.merge(theme.outlinedButtonTheme.style)),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: on),
          child: Padding(padding: AppSpacing.mdAll, child: Builder(builder: builder)),
        ),
      ),
    );
  }
}

/// The card once every step before the goal is settled: the one button that
/// does what the goal is about, or, when the goal cannot be done or nobody could
/// check it, what is said about that instead.
class SetupReadyCard extends ConsumerWidget {
  const SetupReadyCard({required this.workspaceId, required this.goal, super.key});
  final String workspaceId;
  final SetupFirstGoal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return _SetupCard(
      key: const ValueKey('setup-guide-ready'),
      builder: (context) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...switch (goal.can) {
              // an older server does not say it: the steps are all there is to go by
              null => _can(context, ref, l10n.setupGoalReady),
              final SetupGoalCan can => _can(context, ref, setupGoalAnswerWords(l10n, goal.goal, can)),
              final answer => [
                SetupGoalAnswerLine(workspaceId: workspaceId, goal: goal.goal, answer: answer),
              ],
            },
          ],
        ),
    );
  }

  /// That the goal can be done, in [words], and the button that does it.
  List<Widget> _can(BuildContext context, WidgetRef ref, String words) {
    final (label, run) = _act(context, ref);
    return [
      Text(words, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: AppSpacing.sm),
      FilledButton(key: const ValueKey('setup-guide-ready-act'), onPressed: run, child: Text(label)),
    ];
  }

  /// The act of the goal and its name. The new invoice is the line of the New
  /// menu; who may not write one is led to the invoices instead.
  (String, VoidCallback) _act(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    switch (goal.goal) {
      case SetupGoal.invoice:
        final create = ref
            .watch(overviewNewActionsProvider)(context, ref)
            .where((a) => a.id == 'new-invoice')
            .firstOrNull;
        return create == null
            ? (l10n.customerPageInvoices, () => context.go(Routes.invoices))
            : (create.label, () => create.run(context));
      case SetupGoal.classBooking:
        return (l10n.setupGoalOpenCalendar, () => context.go(Routes.calendarSessions));
      case SetupGoal.appointment:
        return (l10n.setupGoalOpenCalendar, () => context.go(Routes.calendar));
      case SetupGoal.placeBooking:
        return (l10n.setupGoalOpenPlan, () => context.go(Routes.plan));
      case SetupGoal.membershipFee:
        return (l10n.setupGoalChargeFees, () => context.go(Routes.money));
      case SetupGoal.quote:
        return (l10n.quotesNew, () => context.push(Routes.moneyQuoteNew));
      case SetupGoal.time:
        final project = ref.watch(setupTimePageProvider).settled;
        return project == null
            ? (l10n.projectsMenu, () => context.push(Routes.moneyProjects))
            : (l10n.memberTimeRecord, () => context.push(project));
    }
  }
}

/// One step as a row: its mark, its name, what stands behind it and what it
/// waits for, with the one thing it offers.
class SetupStepRow extends ConsumerWidget {
  const SetupStepRow({
    required this.step,
    required this.kept,
    required this.selected,
    required this.onOpen,
    required this.onAct,
    super.key,
  });

  final SetupStepStatus step;

  /// Whether a person said yes to its usual values in this session.
  final bool kept;
  final bool selected;
  final VoidCallback onOpen;
  final VoidCallback onAct;

  /// Text larger than this leaves no room for a button beside it.
  static const double _roomyScale = 1.3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final offer = SetupStepActions.offerFor(step, kept: kept);
    final button = switch (offer) {
      null => null,
      SetupStepOffer.keep => TextButton(
        key: ValueKey('setup-step-change-${step.step}'),
        onPressed: onOpen,
        child: Text(l10n.setupValueChange),
      ),
      SetupStepOffer.done || SetupStepOffer.undo => TextButton(
        key: ValueKey('setup-step-${offer.name}-${step.step}'),
        onPressed: onAct,
        child: Text(offer == SetupStepOffer.done ? l10n.setupGuideMarkDone : l10n.readinessSetAsideUndo),
      ),
    };
    // "Mark as done" is a long word in most languages: under the text it leaves
    // the name of the step its room in the narrow list.
    final below = offer == SetupStepOffer.done || MediaQuery.textScalerOf(context).scale(1) > _roomyScale;
    final waits = setupStepWaitsLine(l10n, step);
    return ListTile(
      key: ValueKey('setup-step-${step.step}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      leading: Icon(step.settled ? Icons.check_circle_outline : setupStepIcon(_openState(step))),
      title: Text(l10n.setupStepTitle(step.step)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_line(context, ref, step)),
          if (waits != null) Text(waits),
          if (below) ?button,
        ],
      ),
      trailing: below ? null : button,
      selected: selected,
      onTap: onOpen,
    );
  }

  /// The state whose mark an open step carries: a usual value is ready for the
  /// server, but nobody has said yes to it, so it gets no check mark.
  static SetupStepState _openState(SetupStepStatus step) =>
      step.state == SetupStepState.ready ? SetupStepState.needsConfiguration : step.state;
}
