// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';
import '../feature_names.dart';
import 'feature_switch_flow.dart';

/// The functions [workspace] works with although something they need is switched off (`featuresWithoutNeeds`): one line
/// each with its two answers, for whoever may switch. Nothing at all for everybody else and for every other business.
///
/// The lines scroll by themselves above a page that does not, so that many of them never push it off the screen.
class FeatureMissingNeeds extends ConsumerWidget {
  const FeatureMissingNeeds({super.key, required this.workspace, this.scrolls = false});

  final Workspace workspace;

  /// Whether the lines take at most a third of the window and scroll in it: the page around them has a list of its own.
  final bool scrolls;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageConfiguration)) {
      return const SizedBox.shrink();
    }
    final raw = resolveEnabledFeatures(workspace.featureFlags);
    final marked = featuresWithoutNeeds(workspace.featureFlags);
    final lines = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final feature in featureManifest.keys)
          if (marked.contains(feature))
            _MissingNeed(
              key: ValueKey('feature-missing-need-${feature.name}'),
              workspace: workspace,
              feature: feature,
              // all that has to come on, so that the button names everything it does
              needs: alsoEnabledWith(raw: raw, feature: feature, withoutNeeds: marked.difference({feature})),
              // a page that scrolls as a whole brings its own space at the sides
              side: scrolls ? AppSpacing.lg : AppSpacing.xs,
            ),
      ],
    );
    if (marked.isEmpty || !scrolls) return lines;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 3),
      child: SingleChildScrollView(child: lines),
    );
  }
}

/// One function that works without [needs]: what is the case, and the two ways to settle it.
class _MissingNeed extends ConsumerWidget {
  const _MissingNeed({
    super.key,
    required this.workspace,
    required this.feature,
    required this.needs,
    required this.side,
  });

  final Workspace workspace;
  final WorkspaceFeature feature;
  final List<WorkspaceFeature> needs;

  /// The space left and right of the card.
  final double side;

  /// Room above and below the words, for the names of several functions take a second line on a phone.
  static const _room = EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm);

  /// Writes the answer: the needs switched on, or the function switched off as well.
  Future<void> _answer(BuildContext context, WidgetRef ref, {required bool on}) =>
      switchWorkspaceFeature(context, ref, workspace: workspace, feature: feature, value: on);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final name = featureName(l10n, feature);
    final names = needs.map((f) => featureName(l10n, f)).join(', ');
    return Card(
      margin: EdgeInsets.symmetric(horizontal: side, vertical: AppSpacing.xs),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [
            Text(l10n.featureNeedSwitchedOff(name, names)),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(padding: _room),
                  key: ValueKey('feature-missing-need-on-${feature.name}'),
                  onPressed: () => _answer(context, ref, on: true),
                  child: Text(l10n.processSheetTitleOn(names)),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: _room),
                  key: ValueKey('feature-missing-need-off-${feature.name}'),
                  onPressed: () => _answer(context, ref, on: false),
                  child: Text(l10n.processSheetTitleOff(name)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
