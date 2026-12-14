// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/motion/motion.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/process_status.dart';
import '../../domain/workspace_feature.dart';
import '../feature_names.dart';
import '../process_names.dart';

/// The word for a [ProcessState] — always shown beside its icon, never
/// replaced by a colour (#1327, spec §11).
String processStateLabel(AppLocalizations l10n, ProcessState state) =>
    switch (state) {
      ProcessState.active => l10n.processStateActive,
      ProcessState.partial => l10n.processStatePartial,
      ProcessState.available => l10n.processStateAvailable,
      ProcessState.needsAttention =>
        l10n.processStateNeedsAttention,
    };

IconData _processStateIcon(ProcessState state) => switch (state) {
  ProcessState.active => Icons.check_circle_outline,
  ProcessState.partial => Icons.incomplete_circle_outlined,
  ProcessState.available => Icons.radio_button_unchecked,
  ProcessState.needsAttention => Icons.warning_amber_outlined,
};

Color _stateColor(ThemeData theme, ProcessState state) => switch (state) {
  ProcessState.active => AppStatusColors.successOf(theme.brightness),
  ProcessState.partial => theme.colorScheme.primary,
  ProcessState.available => theme.colorScheme.onSurfaceVariant,
  ProcessState.needsAttention => theme.colorScheme.error,
};

/// One business process on the Features overview (#1327).
///
/// The header is ONE semantics node — name, state and counts in one
/// announcement — and the expanded detail follows it in reading and
/// focus order, subprocess by subprocess, so a keyboard walks process →
/// subprocess → feature. No switch lives here: turning features on and
/// off stays on the switches view until the atomic process activation
/// of #1329 exists, and tapping a feature goes there.
const _offNamesShown = 3;

class ProcessCard extends StatelessWidget {
  const ProcessCard({
    super.key,
    required this.status,
    required this.expanded,
    required this.onToggle,
    required this.onOpenFeature,
    this.onChange,
    this.subprocessKeys = const {},
  });

  final ProcessStatus status;
  final bool expanded;
  final VoidCallback onToggle;
  final ValueChanged<WorkspaceFeature> onOpenFeature;

  /// #1329 — switch a whole process, or one subprocess, on or off: the
  /// host opens the one preview-and-apply sheet. Null keeps the card
  /// read-only.
  final void Function(List<String> subprocessKeys, {required bool activate})? onChange;

  /// Keys for the subprocess rows, so a search hit can scroll to one.
  final Map<String, GlobalKey> subprocessKeys;

  /// #3072 — "Partial" says which features are switched off: the first
  /// [_offNamesShown] by name, then how many more.
  String _offNote(AppLocalizations l10n) {
    final off = status.offFeatures;
    final shown = [
      for (final f in off.take(_offNamesShown)) featureName(l10n, f),
    ];
    final more = off.length - shown.length;
    return l10n.processOffNote(
      more > 0 ? '${shown.join(', ')} +$more' : shown.join(', '),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final copy = processCopy(l10n, status.process.key);
    final counts = [
      l10n.processSubprocessCount(
            status.activeSubprocessCount,
            status.subprocesses.length,
          ),
      l10n.processFeatureCount(status.enabledCount, status.capabilityCount),
    ];
    final warnings = [
      if (status.heldBackCount > 0)
        l10n.processHeldBack(status.heldBackCount),
      if (status.outsidePrerequisites.isNotEmpty) _alsoNeeds(l10n),
      if (status.state == ProcessState.partial) _offNote(l10n),
    ];
    final stateLabel = processStateLabel(l10n, status.state);

    return Card(
      key: ValueKey('process-${status.process.key}'),
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            key: ValueKey('process-header-${status.process.key}'),
            container: true,
            button: true,
            expanded: expanded,
            excludeSemantics: true,
            label: [copy.title, stateLabel, ...counts, ...warnings].join('. '),
            onTap: onToggle,
            child: InkWell(
              key: const ValueKey('process-card-expand-less'),
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(copy.title, style: theme.textTheme.titleMedium),
                          const SizedBox(height: AppSpacing.xs),
                          _StateLine(state: status.state, label: stateLabel),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            copy.description,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            counts.join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                          for (final warning in warnings) _Note(text: warning),
                        ],
                      ),
                    ),
                    Icon(expanded ? Icons.expand_less : Icons.expand_more),
                  ],
                ),
              ),
            ),
          ),
          MotionReveal(
            child: expanded
                ? _Detail(
                    key: ValueKey('process-detail-${status.process.key}'),
                    status: status,
                    subprocessKeys: subprocessKeys,
                    onOpenFeature: onOpenFeature,
                    onChange: onChange,
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  String _alsoNeeds(AppLocalizations l10n) {
    final names = status.outsidePrerequisites
        .map(
          (p) =>
              '${featureName(l10n, p.feature)} '
              '(${processLabel(l10n, p.processKey)})',
        )
        .join(', ');
    return l10n.processAlsoNeeds(names);
  }
}

class _StateLine extends StatelessWidget {
  const _StateLine({required this.state, required this.label});

  final ProcessState state;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(
          _processStateIcon(state),
          size: 18,
          color: _stateColor(theme, state),
        ),
        const SizedBox(width: AppSpacing.xs),
        Flexible(child: Text(label, style: theme.textTheme.labelLarge)),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}

/// What the process is made of: each subprocess with its state, and
/// each of its features with what it is doing.
class _Detail extends StatelessWidget {
  const _Detail({
    super.key,
    required this.status,
    required this.subprocessKeys,
    required this.onOpenFeature,
    required this.onChange,
  });

  final ProcessStatus status;
  final Map<String, GlobalKey> subprocessKeys;
  final ValueChanged<WorkspaceFeature> onOpenFeature;
  final void Function(List<String> subprocessKeys, {required bool activate})? onChange;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        if (onChange case final change?)
          _ChangeActions(
            keyPrefix: 'process',
            id: status.process.key,
            canSwitchOn: status.state != ProcessState.active,
            canSwitchOff: status.enabledCount > 0,
            onChange: (activate) => change(
              [for (final s in status.subprocesses) s.subprocess.key],
              activate: activate,
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.md,
            top: AppSpacing.sm,
            right: AppSpacing.md,
          ),
          child: Text(
            l10n.processSwitchHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        for (final sub in status.subprocesses) ...[
          _SubprocessHeading(
            key: subprocessKeys[sub.subprocess.key],
            status: sub,
            actions: onChange == null
                ? null
                : _ChangeActions(
                    keyPrefix: 'sub',
                    id: sub.subprocess.key,
                    compact: true,
                    canSwitchOn: sub.state != ProcessState.active,
                    canSwitchOff: sub.enabled.isNotEmpty,
                    onChange: (activate) =>
                        onChange!([sub.subprocess.key], activate: activate),
                  ),
          ),
          for (final feature in sub.subprocess.capabilities)
            if (_stateOf(sub, feature) case final line?)
              ListTile(
                key: ValueKey('process-feature-${feature.name}'),
                contentPadding: const EdgeInsets.only(
                  left: AppSpacing.xl,
                  right: AppSpacing.md,
                ),
                leading: Icon(line.icon),
                title: Text(featureName(l10n, feature)),
                subtitle: Text(line.label(l10n)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onOpenFeature(feature),
              ),
        ],
        const SizedBox(height: AppSpacing.sm),
      ],
    );
  }

  /// Null for a feature this subprocess does not list as selectable —
  /// an internal capability has no row.
  _FeatureLine? _stateOf(SubprocessStatus sub, WorkspaceFeature feature) {
    if (sub.enabled.contains(feature)) {
      return (
        icon: Icons.check,
        label: (l10n) => l10n.processFeatureOn,
      );
    }
    for (final held in sub.heldBack) {
      if (held.feature != feature) continue;
      return (
        icon: Icons.pause_circle_outline,
        label: (l10n) {
          final parent = featureName(l10n, held.waitingFor);
          return l10n.processFeatureWaiting(parent);
        },
      );
    }
    if (sub.off.contains(feature)) {
      return (
        icon: Icons.remove,
        label: (l10n) => l10n.processFeatureOff,
      );
    }
    return null;
  }
}

typedef _FeatureLine = ({
  IconData icon,
  String Function(AppLocalizations l10n) label,
});

class _SubprocessHeading extends StatelessWidget {
  const _SubprocessHeading({super.key, required this.status, this.actions});

  final SubprocessStatus status;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final copy = processCopy(l10n, status.subprocess.key);
    final stateLabel = processStateLabel(l10n, status.state);
    final count =
        l10n.processFeatureCount(
          status.enabled.length,
          status.capabilityCount,
        );
    return Semantics(
      container: true,
      header: true,
      excludeSemantics: true,
      label: [copy.title, stateLabel, count].join('. '),
      child: Padding(
        padding: const EdgeInsets.only(
          left: AppSpacing.md,
          top: AppSpacing.md,
          right: AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(copy.title, style: theme.textTheme.titleSmall),
            Text(
              copy.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            _StateLine(state: status.state, label: '$stateLabel · $count'),
            ?actions,
          ],
        ),
      ),
    );
  }
}

/// Switch on / Switch off for a process or a subprocess (#1329). Only
/// the choice that changes something is offered.
class _ChangeActions extends StatelessWidget {
  const _ChangeActions({
    required this.keyPrefix,
    required this.id,
    required this.canSwitchOn,
    required this.canSwitchOff,
    required this.onChange,
    this.compact = false,
  });

  final String keyPrefix;
  final String id;
  final bool canSwitchOn;
  final bool canSwitchOff;
  final bool compact;
  final ValueChanged<bool> onChange;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final on = l10n.processSwitchOn;
    final off = l10n.processSwitchOff;
    return Padding(
      padding: compact
          ? const EdgeInsets.only(top: AppSpacing.xs)
          : const EdgeInsets.only(
            left: AppSpacing.md,
            top: AppSpacing.sm,
            right: AppSpacing.md,
          ),
      child: Wrap(
        spacing: AppSpacing.sm,
        children: [
          if (canSwitchOn)
            if (compact) TextButton(
                    key: ValueKey('$keyPrefix-on-$id'),
                    onPressed: () => onChange(true),
                    child: Text(on),
                  ) else FilledButton.tonalIcon(
                    key: ValueKey('$keyPrefix-on-$id'),
                    onPressed: () => onChange(true),
                    icon: const Icon(Icons.toggle_on_outlined),
                    label: Text(on),
                  ),
          if (canSwitchOff)
            if (compact) TextButton(
                    key: ValueKey('$keyPrefix-off-$id'),
                    onPressed: () => onChange(false),
                    child: Text(off),
                  ) else OutlinedButton.icon(
                    key: ValueKey('$keyPrefix-off-$id'),
                    onPressed: () => onChange(false),
                    icon: const Icon(Icons.toggle_off_outlined),
                    label: Text(off),
                  ),
        ],
      ),
    );
  }
}
