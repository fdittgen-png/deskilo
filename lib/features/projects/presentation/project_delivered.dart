// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How much of a project is delivered, by the weight of its milestones, and which one comes next.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/project_overview.dart';

/// The share delivered in words over its bar, and the next milestone with its day. Nothing for a project without
/// milestones, and while the business does not have the function.
class ProjectDelivered extends ConsumerWidget {
  const ProjectDelivered({super.key, required this.overview});

  final ProjectOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final percent = overview.percent;
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.projectMilestones);
    if (percent == null || !on) return const SizedBox.shrink();
    final l10n = context.l10n, next = overview.nextMilestone;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.projectMilestoneDelivered(appFormatOf(context).ratePercent(percent)), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AppSpacing.xs),
          // the line above says the number
          ExcludeSemantics(
            child: LinearProgressIndicator(key: const ValueKey('project-delivered'), value: percent / 100),
          ),
          if (next != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              [
                l10n.projectMilestoneNext(next.title),
                if (next.due case final due?) appFormatOf(context).isoDay(due),
              ].join(' · '),
            ),
          ],
        ],
      ),
    );
  }
}
