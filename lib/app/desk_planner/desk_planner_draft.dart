// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the draft beside the week: the changes planned, in the order they will be applied, each with its
// words and a way to take it out; Publish applies them all or none, Discard takes them all out. Nothing here reaches
// the timetable, the sessions or anyone who books until Publish.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import 'desk_planner_edits.dart';

/// The key of the Publish button.
@visibleForTesting
const Key deskPlannerPublishKey = ValueKey('planner-publish');

/// The draft panel's measures: fits of content, never postures of the window.
abstract final class _Metrics {
  // content-fit: a change's words on two lines beside its remove button
  static const double width = 300;
}

class PlannerDraftPanel extends ConsumerWidget {
  const PlannerDraftPanel({required this.workspaceId, required this.draft, required this.words, super.key});

  final String workspaceId;
  final SessionChangeSet? draft;
  final PlanChangeWords words;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final changes = draft?.changes ?? const <PlanChange>[];
    return Container(
      key: const ValueKey('planner-draft'),
      width: _Metrics.width,
      decoration: BoxDecoration(border: Border(left: BorderSide(color: theme.colorScheme.outlineVariant))),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.invoicingStatusDraft, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            changes.isEmpty ? l10n.sessionPlannerDraftEmpty : l10n.sessionPlannerDraftCount(changes.length),
            key: const ValueKey('planner-draft-count'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: ListView(
              children: [
                for (final (i, change) in changes.indexed)
                  ListTile(
                    key: ValueKey('planner-change-$i'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Text('${i + 1}', style: theme.textTheme.labelMedium),
                    title: Text(words.of(change)),
                    trailing: IconButton(
                      key: ValueKey('planner-change-remove-$i'),
                      tooltip: l10n.sessionPlannerRemoveChange,
                      icon: const Icon(Icons.close),
                      onPressed: () async {
                        await ref.read(sessionPlanCommandsProvider).withdraw(workspaceId, i);
                        ref.invalidate(sessionPlanDraftProvider(workspaceId));
                      },
                    ),
                  ),
              ],
            ),
          ),
          FilledButton.icon(
            key: deskPlannerPublishKey,
            icon: const Icon(Icons.publish_outlined),
            label: Text(l10n.sessionPlannerPublish),
            onPressed: switch (draft) {
              final d? when d.changes.isNotEmpty => () => PlannerEdits.publish(context, ref, workspaceId, d, words),
              _ => null,
            },
          ),
          const SizedBox(height: AppSpacing.xs),
          TextButton(
            key: const ValueKey('planner-discard'),
            onPressed: changes.isEmpty
                ? null
                : () async {
                    await ref.read(sessionPlanCommandsProvider).discard(workspaceId);
                    ref.invalidate(sessionPlanDraftProvider(workspaceId));
                  },
            child: Text(l10n.sessionPlannerDiscard),
          ),
        ],
      ),
    );
  }
}
