// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_process.dart';
import '../../providers/workspace_providers.dart';
import '../feature_choice_words.dart';
import '../feature_copy.dart';
import '../feature_names.dart';
import '../feature_when_off_copy.dart';
import '../process_names.dart';

/// #1328 — one capability, explained: where it sits, what it provides,
/// what happens when it is off, what it requires, what uses it, and why
/// it is on or off right now.
///
/// Read-only. Every relationship shown is read from the registry
/// (`requirementChain`, `dependentFeatures`, the process registry) at
/// build time: remove an edge from the manifest and this sheet stops
/// showing it. Nothing here writes; "Change it" hands the feature to the
/// switches view, which is the write path for one flag.
///
/// It says what is true and nothing more: *switched on*, *needed by X*,
/// *held back: needs Y*. "Selected through process P" is not stored, so
/// it is not claimed. Who set the switch, and on which way, stands in one
/// line below, where the server has a record of it.
Future<void> showFeatureDetailSheet(
  BuildContext context, {
  required WorkspaceFeature feature,
  required Set<WorkspaceFeature> raw,
  Set<WorkspaceFeature> withoutNeeds = const {},
  required ValueChanged<WorkspaceFeature> onChange,
}) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _FeatureDetailSheet(
        feature: feature,
        raw: raw,
        withoutNeeds: withoutNeeds,
        onChange: (f) {
          Navigator.of(sheetContext).pop();
          onChange(f);
        },
      ),
    );

class _FeatureDetailSheet extends StatelessWidget {
  const _FeatureDetailSheet({
    required this.feature,
    required this.raw,
    required this.withoutNeeds,
    required this.onChange,
  });

  final WorkspaceFeature feature;

  /// The RAW stored set: a child stored on under an off parent is
  /// explained as held back, not hidden.
  final Set<WorkspaceFeature> raw;

  /// The functions whose needs are not asked in this business (`needsLeftOut`).
  final Set<WorkspaceFeature> withoutNeeds;
  final ValueChanged<WorkspaceFeature> onChange;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final effective = effectiveFeatures(raw, withoutNeeds: withoutNeeds);
    // what it needs is said whether or not this business is asked for it
    final requires = requirementChain(feature);
    final usedBy = [
      for (final f in dependentFeatures(feature))
        if (!hiddenCapabilities(raw).containsKey(f)) f,
    ];
    final home = homeProcessOf(feature);
    final path = [
      if (home != null) processLabel(l10n, home),
      for (final process in workspaceProcesses)
        for (final sub in process.subprocesses)
          if (sub.capabilities.contains(feature)) processLabel(l10n, sub.key),
    ].join(' › ');

    return SafeArea(
      child: SingleChildScrollView(
        padding: AppSpacing.gutterAll,
        child: Column(
          key: ValueKey('feature-detail-${feature.name}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(featureName(l10n, feature), style: theme.textTheme.titleMedium),
            if (path.isNotEmpty)
              Text(path,
                  key: const ValueKey('feature-detail-path'),
                  style: theme.textTheme.bodySmall),
            const SizedBox(height: AppSpacing.sm),
            _WhyLine(feature: feature, raw: raw, effective: effective, withoutNeeds: withoutNeeds),
            _ChoiceLine(feature: feature, on: raw.contains(feature)),
            const SizedBox(height: AppSpacing.sm),
            _Heading(l10n.featureDetailProvides),
            Text(featureDescription(l10n, feature)),
            if (feature == WorkspaceFeature.adminInvoicing)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  l10n.featureDetailGrantsPermission(
                        l10n.permIssueInvoices,
                      ),
                  key: const ValueKey('feature-detail-permission'),
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            _Heading(l10n.featureDetailWhenOff),
            Text(featureWhenOff(l10n, feature), key: const ValueKey('feature-detail-when-off')),
            _Relation(
              keyName: 'requires',
              title: l10n.featureDetailRequires,
              features: requires,
              home: home,
              mark: (f) => effective.contains(f)
                  ? Icons.check
                  : (raw.contains(f) ? Icons.pause_circle_outline : Icons.remove),
            ),
            _Relation(
              keyName: 'used-by',
              title: l10n.featureDetailUsedBy,
              features: usedBy,
              home: home,
              mark: (f) => effective.contains(f)
                  ? Icons.check
                  : (raw.contains(f) ? Icons.pause_circle_outline : Icons.remove),
            ),
            ExpansionTile(
              key: const ValueKey('feature-detail-technical'),
              tilePadding: EdgeInsets.zero,
              title: Text(l10n.featureDetailTechnical),
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.featureDetailKey),
                  subtitle: SelectableText(feature.dbKey,
                      key: const ValueKey('feature-detail-db-key'),
                      style: const TextStyle(fontFamily: 'monospace')),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              key: const ValueKey('feature-detail-change'),
              onPressed: () => onChange(feature),
              icon: const Icon(Icons.tune),
              label: Text(l10n.featureDetailChange),
            ),
          ],
        ),
      ),
    );
  }
}

/// Why the capability is on or off right now — what is true, only.
class _WhyLine extends StatelessWidget {
  const _WhyLine({
    required this.feature,
    required this.raw,
    required this.effective,
    required this.withoutNeeds,
  });

  final WorkspaceFeature feature;
  final Set<WorkspaceFeature> raw;
  final Set<WorkspaceFeature> effective;
  final Set<WorkspaceFeature> withoutNeeds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final String text;
    final IconData icon;
    final String keyName;
    if (effective.contains(feature)) {
      final neededBy = [
        for (final f in dependentFeatures(feature))
          if (effective.contains(f) && !internalCapabilities.containsKey(f)) f,
      ];
      if (neededBy.isEmpty) {
        text = l10n.featureDetailOn;
        keyName = 'on';
      } else {
        final names = neededBy.map((f) => featureName(l10n, f)).join(', ');
        text = l10n.featureDetailOnNeededBy(names);
        keyName = 'on-needed';
      }
      icon = Icons.check_circle_outline;
    } else if (raw.contains(feature)) {
      final waiting = switchKeepingOff(raw, feature, withoutNeeds: withoutNeeds);
      text = l10n.featureDetailHeldBack(featureName(l10n, waiting));
      icon = Icons.pause_circle_outline;
      keyName = 'held-back';
    } else {
      text = l10n.featureDetailOff;
      icon = Icons.radio_button_unchecked;
      keyName = 'off';
    }
    return Row(
      key: ValueKey('feature-detail-why-$keyName'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: AppSpacing.xs),
        Expanded(child: Text(text)),
      ],
    );
  }
}

/// Who chose the switch, when and on which way; nothing where that is not known.
class _ChoiceLine extends ConsumerWidget {
  /// The line for [feature], whose switch stands [on] or off here.
  const _ChoiceLine({required this.feature, required this.on});

  final WorkspaceFeature feature;
  final bool on;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choice = ref.watch(featureChoicesProvider).settled?[feature];
    // another person may have switched it since this page was read: the line would contradict the one above it
    if (choice == null || choice.on != on) return const SizedBox.shrink();
    final line = featureChoiceLine(context.l10n, ref.watch(appFormatProvider), choice);
    if (line == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Text(
        line,
        key: const ValueKey('feature-detail-choice'),
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      );
}

/// Requires / Used by: each related capability with its state mark, and
/// "in ‹process›" when it lives in another process — the cross-process
/// edge said in words, never in colour alone.
class _Relation extends StatelessWidget {
  const _Relation({
    required this.keyName,
    required this.title,
    required this.features,
    required this.home,
    required this.mark,
  });

  final String keyName;
  final String title;
  final List<WorkspaceFeature> features;
  final String? home;
  final IconData Function(WorkspaceFeature feature) mark;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      key: ValueKey('feature-detail-$keyName'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(title),
        if (features.isEmpty)
          Text(l10n.featureDetailNone,
              style: Theme.of(context).textTheme.bodySmall)
        else
          for (final f in features)
            ListTile(
              key: ValueKey('feature-detail-$keyName-${f.name}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(mark(f), size: 18),
              title: Text(featureName(l10n, f)),
              subtitle: homeProcessOf(f) != null && homeProcessOf(f) != home
                  ? Text(l10n.processInProcess(
                          processLabel(l10n, homeProcessOf(f)!)))
                  : null,
            ),
      ],
    );
  }
}
