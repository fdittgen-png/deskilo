// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the first thing a business wants to do can be done, as the guide,
// its banner and the check before going live say it: one sentence and at most
// one button.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/setup_status.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/local_setup_providers.dart';
import '../../providers/workspace_providers.dart';
import '../setup_step_words.dart';
import 'setup_return_bar.dart';

/// The sentence for [answer] about [goal] and the button that goes with it: the
/// step or the page that repairs what is missing, or Try again for what could
/// not be checked. Nothing to do has no button of its own.
class SetupGoalAnswerLine extends ConsumerWidget {
  const SetupGoalAnswerLine({
    required this.workspaceId,
    required this.goal,
    required this.answer,
    this.repair,
    this.lead,
    this.otherwise,
    super.key,
  });

  final String workspaceId;
  final SetupGoal goal;
  final SetupGoalAnswer answer;

  /// Where the missing piece is repaired; null when no step does it, and where
  /// the page has a button for that step already.
  final SetupStepStatus? repair;

  /// The goal's name before the sentence, for a place that has no title.
  final String? lead;

  /// The button of the place itself, while the answer has none.
  final Widget? otherwise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final words = setupGoalAnswerWords(l10n, goal, answer);
    final button = _button(context, ref) ?? otherwise;
    return Wrap(
      spacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          container: true,
          // after Try again the new answer is read out
          liveRegion: true,
          child: Text(
            switch (lead) {
              final title? => l10n.setupGoalBannerLine(title, words),
              null => words,
            },
            key: const ValueKey('setup-goal-answer'),
          ),
        ),
        ?button,
      ],
    );
  }

  /// What the person can do about [answer]; null for nothing.
  Widget? _button(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    switch (answer) {
      case SetupGoalCan():
        return null;
      case SetupGoalUnchecked():
        // no second question while the first is on its way
        final asking = ref.watch(workspaceSetupStatusProvider(workspaceId)).isLoading;
        return TextButton(
          key: const ValueKey('setup-goal-retry'),
          onPressed: asking ? null : () => readSetupAgain(ProviderScope.containerOf(context, listen: false), workspaceId),
          child: Text(l10n.commonRetry),
        );
      case SetupGoalLacks(piece: SetupGoalPiece.noCustomer):
        return _mayAddCustomer(ref)
            ? TextButton(
                key: const ValueKey('setup-goal-repair'),
                onPressed: () => unawaited(_repairOn(context, Routes.moneyCustomers)),
                child: Text(l10n.billingCustomersTitle),
              )
            : null;
      case SetupGoalLacks(piece: SetupGoalPiece.noProject || SetupGoalPiece.noOpenProject):
        return _mayOpenProjects(ref)
            ? TextButton(
                key: const ValueKey('setup-goal-repair'),
                onPressed: () => unawaited(_repairOn(context, Routes.moneyProjects)),
                child: Text(l10n.projectsMenu),
              )
            : null;
      case SetupGoalLacks():
        final step = repair;
        if (step == null) return null;
        return TextButton(
          key: const ValueKey('setup-goal-repair'),
          onPressed: () => unawaited(
            openStepScreen(
              ProviderScope.containerOf(context, listen: false),
              GoRouter.of(context),
              step: step.step,
              route: step.route,
            ),
          ),
          child: Text(l10n.setupStepTitle(step.step)),
        );
    }
  }

  /// Whether the reader can add a customer: the function is on and theirs to use.
  static bool _mayAddCustomer(WidgetRef ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.billingCustomers) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageBillingCustomers);

  /// Whether the reader can make and open projects: they issue invoices, and standalone invoicing is on.
  static bool _mayOpenProjects(WidgetRef ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.standaloneInvoicing) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);

  /// Opens [page], where the missing piece is made, and asks again once the person is back.
  Future<void> _repairOn(BuildContext context, String page) async {
    final container = ProviderScope.containerOf(context, listen: false);
    await context.push(page);
    if (context.mounted) readSetupAgain(container, workspaceId);
  }
}

/// The setup status that could not be read at all: that nothing was checked,
/// why, and Try again.
class SetupReadFailed extends StatelessWidget {
  const SetupReadFailed({required this.error, required this.onRetry, this.bannerKey, super.key});

  final Object error;
  final VoidCallback onRetry;

  /// The key of the banner with the reason.
  final Key? bannerKey;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(context.l10n.setupGoalUnchecked, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: AppSpacing.sm),
      ReadFailureBanner(key: bannerKey, error: error, onRetry: onRetry),
    ],
  );
}
