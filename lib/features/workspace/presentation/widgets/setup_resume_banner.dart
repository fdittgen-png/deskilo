// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2869 (ADR 0047 §6) — with the setup guide on, one compact banner takes
// the place of the two settings cards: the first goal of the business, how
// many of the steps before it are done, the next one, and Resume. Nothing
// once the goal is reached.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/setup_guide_plan.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_readiness.dart';
import '../../providers/business_kind_providers.dart';
import '../../providers/local_setup_providers.dart';
import '../../providers/workspace_providers.dart';
import '../setup_step_words.dart';
import 'setup_goal_answer_line.dart';

/// The way back to the setup guide of [workspaceId], in the words of the
/// guide's own page: the first goal and whether it can be done, with the way to
/// what is missing; from a server that does not say it, "1 of 2 done" and the
/// step to do now.
class SetupResumeBanner extends ConsumerWidget {
  const SetupResumeBanner({
    super.key,
    required this.workspaceId,
    this.compact = false,
  });
  final String workspaceId;

  /// One dense text without a title, for a screen whose content must stay in
  /// view (Reserve); on a phone its three lines hold the next step too.
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final plan = _watchPlan(ref, workspaceId);
    final goal = plan?.goal;
    if (plan == null || goal == null) return const SizedBox.shrink();
    final title = setupGoalTitle(l10n, goal.goal);
    final answer = goal.can;
    final resume = TextButton(
      key: const ValueKey('setup-resume-open'),
      onPressed: () => context.push(Routes.setup),
      child: Text(l10n.setupGuideResume),
    );
    final progress = setupGoalProgressLine(l10n, goal, plan.next);
    final card = Card(
      key: const ValueKey('setup-resume-banner'),
      margin: EdgeInsets.symmetric(
        vertical: compact ? AppSpacing.xs : AppSpacing.sm,
      ),
      child: ListTile(
        dense: compact,
        leading: const Icon(Icons.checklist_outlined),
        title: compact ? null : Text(title),
        subtitle: answer == null
            ? Text(
                compact ? l10n.setupGoalBannerLine(title, progress) : progress,
                maxLines: compact ? 3 : null,
                overflow: compact ? TextOverflow.ellipsis : null,
              )
            : SetupGoalAnswerLine(
                workspaceId: workspaceId,
                goal: goal.goal,
                answer: answer,
                repair: plan.repairs == null ? null : plan.next,
                lead: compact ? title : null,
                otherwise: resume,
              ),
        trailing: answer == null ? resume : null,
      ),
    );
    // Without its title the compact line still names itself to a reader.
    return compact ? Semantics(label: l10n.setupGuideTitle, child: card) : card;
  }
}

/// What the setup guide of [workspaceId] shows; null until its status is read.
SetupGuidePlan? _watchPlan(WidgetRef ref, String workspaceId) {
  final status = ref.watch(visibleSetupStatusProvider(workspaceId)).value;
  return status == null ? null : SetupGuidePlan.of(status);
}

/// The guide's banner for [workspaceId] when the guide is on, the reader
/// [configures] the space and its first goal is still ahead; null otherwise.
Widget? setupResumeBannerFor(
  WidgetRef ref,
  String? workspaceId, {
  required bool configures,
  bool compact = false,
}) {
  if (workspaceId == null || !configures || !setupGuideOpenFor(ref, workspaceId)) return null;
  return _watchPlan(ref, workspaceId)?.goal == null
      ? null
      : SetupResumeBanner(workspaceId: workspaceId, compact: compact);
}

/// The readiness sections of [workspaceId], for a surface outside this
/// feature that guides by them (Reserve's get-started card). They follow the
/// first goal: null once it is reached and when the owner wants none any more, null while the setup guide's banner
/// names the step before it, so that no second one stands beside it, and null
/// until it is known which of these holds.
List<ReadinessSection>? watchGuidingReadiness(
  WidgetRef ref,
  String workspaceId,
) {
  final status = ref.watch(visibleSetupStatusProvider(workspaceId));
  if (status.isLoading && !status.hasValue) return null;
  if (status.value?.goalChoices.none ?? false) return null;
  final goal = status.value?.firstGoal;
  if (goal != null && (goal.reached || setupGuideOpenFor(ref, workspaceId))) return null;
  return ref.watch(workspaceReadinessProvider(workspaceId)).value;
}

/// Configuration stays reachable after setup, while its feature is enabled.
bool setupGuideOpenFor(WidgetRef ref, String? workspaceId) {
  if (workspaceId == null ||
      !ref
          .watch(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.setupGuide)) {
    return false;
  }
  return true;
}
