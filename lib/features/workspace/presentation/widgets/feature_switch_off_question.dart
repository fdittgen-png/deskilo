// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../domain/feature_records.dart';
import '../../domain/workspace_feature.dart';
import '../feature_names.dart';
import '../feature_when_off_copy.dart';

/// What stays stored of [features], which go off: one line for each that has records ([records]), or that the numbers could
/// not be read (null), and one without a number for each whose records nobody counts. Nothing at all when nothing is kept.
class FeatureRecordsKept extends StatelessWidget {
  /// Shows the lines in the order the functions have on Features.
  const FeatureRecordsKept({required this.features, required this.records, super.key});

  /// Every function that stops working.
  final Iterable<WorkspaceFeature> features;

  /// The numbers by function; null: they could not be read.
  final Map<WorkspaceFeature, int>? records;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final uncounted = features.toSet().intersection(featuresWithUncountedRecords);
    final counted = records;
    final lines = [
      for (final feature in featureManifest.keys)
        if (counted?[feature] case final number?)
          l10n.featureSwitchOffRecords(featureName(l10n, feature), number)
        else if (uncounted.contains(feature))
          l10n.featureSwitchOffUncounted(featureName(l10n, feature)),
    ];
    if (lines.isEmpty && counted != null) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('feature-records-kept'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        if (lines.isNotEmpty) Text(l10n.featureSwitchOffStays, style: Theme.of(context).textTheme.titleSmall),
        for (final line in lines) Text(line),
        if (counted == null) Text(l10n.featureSwitchOffUnread),
      ],
    );
  }
}

/// Asks once before [feature] goes off: what goes with it ([waiting]), how many records stay stored ([records], null when
/// that could not be read) and what keeps applying. A sheet on a phone, a dialog from a tablet on. True only when the
/// person says yes.
Future<bool> confirmFeatureOff(
  BuildContext context, {
  required WorkspaceFeature feature,
  required List<WorkspaceFeature> waiting,
  required Map<WorkspaceFeature, int>? records,
}) async {
  final yes = await showTask<bool>(
    context,
    size: TaskSize.short,
    builder: (_) => _SwitchOffQuestion(feature: feature, waiting: waiting, records: records),
  );
  return yes ?? false;
}

/// The body of the question of [confirmFeatureOff].
class _SwitchOffQuestion extends StatelessWidget {
  const _SwitchOffQuestion({required this.feature, required this.waiting, required this.records});

  final WorkspaceFeature feature;
  final List<WorkspaceFeature> waiting;
  final Map<WorkspaceFeature, int>? records;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final titles = Theme.of(context).textTheme;
    return SafeArea(
      key: const ValueKey('feature-switch-off-dialog'),
      child: SingleChildScrollView(
        padding: AppSpacing.gutterAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.md,
          children: [
            Text(l10n.featureSwitchOffTitle(featureName(l10n, feature)), style: titles.titleLarge),
            if (waiting.isNotEmpty)
              Text(l10n.featureSwitchOffGoesWith(waiting.map((f) => featureName(l10n, f)).join(', '))),
            FeatureRecordsKept(features: [feature, ...waiting], records: records),
            for (final f in [feature, ...waiting])
              if (featureKeptWhileOff(l10n, f, const {}) case final sentence?)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(featureName(l10n, f), style: titles.titleSmall),
                    Text(sentence),
                  ],
                ),
            Text(l10n.featureSwitchOffBack),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: AppSpacing.sm,
              overflowSpacing: AppSpacing.sm,
              overflowAlignment: OverflowBarAlignment.end,
              children: [
                TextButton(
                  key: const ValueKey('feature-switch-off-cancel'),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                ),
                FilledButton(
                  key: const ValueKey('feature-switch-off-confirm'),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(l10n.processSwitchOff),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
