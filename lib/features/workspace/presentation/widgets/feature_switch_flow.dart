// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1851 B — what one switch on the Features screen does, from the tap to
// the confirmed row: plan the switch (feature_switch.dart), ask for
// consent when it turns on an experimental feature (naming its stage and
// what comes on with it), write the delta against the flags it was read
// as, and say what really happened — written, changed meanwhile (nothing
// written), unconfirmed, or failed.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/observe/command_outcome.dart';
import '../../../../core/observe/task_ids.dart';
import '../../../../core/observe/task_observer.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/feature_switch.dart';
import '../../domain/feature_flags_write.dart';
import '../../domain/feature_lifecycle.dart';
import '../../domain/feature_operation.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_tasks.dart';
import '../../providers/workspace_providers.dart';
import '../feature_names.dart';
import '../feature_when_off_copy.dart';
import 'feature_maturity_badge.dart';
import 'feature_opt_in_dialog.dart';

/// Switches [feature] to [value] for [workspace], whose stored set is
/// [enabled]; [assessments] decide which features ask for consent, the
/// app's own unless a caller holds others.
Future<void> switchWorkspaceFeature(
  BuildContext context,
  WidgetRef ref, {
  required Workspace workspace,
  required Set<WorkspaceFeature> enabled,
  required WorkspaceFeature feature,
  required bool value,
  Map<WorkspaceFeature, FeatureAssessment> assessments = featureAssessments,
}) async {
  final l10n = context.l10n;
  // #800 — switching one ON switches on everything it NEEDS.
  //
  // A switch that can be flipped green while the feature stays absent
  // is the worst kind of setting: the owner has configured the thing
  // and the app disagrees, with nothing on screen to explain it.
  // #1851 B — the preview and the exact write it stands for: what comes
  // on with it, which experimental features need a yes, and the
  // read-set the write is conditioned on.
  final plan = planFeatureSwitch(
    raw: enabled,
    feature: feature,
    value: value,
    needsOptIn: (f) => featureNeedsOptIn(f, assessments: assessments),
  );
  final the = (feature: feature, value: value, enabled: enabled, assessments: assessments);
  // Without a question nothing is awaited: the attempt has to be noted before the recorder looks whether the tap
  // was already told by its own screen, or the same press stands twice in the recording.
  if (_asks(plan, enabled) &&
      !await _asked(context, plan, the, onDeclined: () => taskObserver.step(WorkspaceActions.declineOptIn))) {
    return;
  }
  if (!context.mounted) return;
  // #1884 — the task recorder notes the attempt, then the real result.
  final recorded = taskObserver.attempt(WorkspaceActions.switchFeature,
    target: feature.name,
    payload: {'switch_to': value ? 'on' : 'off'},
  );
  try {
    await applyFeatureSwitch(ref, workspace: workspace, plan: plan);
  } on FeatureFlagsConflict catch (e, st) {
    recorded?.resolve(
      SettingOutcomes.notSaved,
      payload: const {'refusal': 'conflict'},
    );
    // The decision is stale and nothing was written: read the row again
    // and let the owner decide on what is there now.
    TraceLogger.instance.warn(
      'workspace',
      'feature switch conflicted',
      error: e,
      stackTrace: st,
    );
    ref.invalidate(myWorkspacesProvider);
    if (context.mounted) {
      AppSnack.info(
        context,
        l10n.featureChangedMeanwhile,
        replace: true,
      );
    }
    return;
  } on FeatureFlagsUnconfirmed catch (e, st) {
    recorded?.resolve(SettingOutcomes.unknown);
    TraceLogger.instance.warn(
      'workspace',
      'feature switch unconfirmed',
      error: e,
      stackTrace: st,
    );
    if (context.mounted) {
      AppSnack.info(
        context,
        l10n.featureChangeUnconfirmed,
        replace: true,
      );
    }
    return;
  } on Object catch (e, st) {
    recorded?.resolveWith(
      errorObservation(
        e,
        refused: SettingOutcomes.notSaved,
        unknown: SettingOutcomes.unknown,
      ),
    );
    TraceLogger.instance.error(
      'workspace',
      'set feature flags failed',
      error: e,
      stackTrace: st,
    );
    if (context.mounted) {
      AppSnack.error(
        context,
        l10n.processChangeFailed,
      );
    }
    return;
  }
  recorded?.resolve(SettingOutcomes.saved);
  if (context.mounted) _tellAlsoOn(context, plan);
}

/// Names what else came on with [plan]: a cascade nobody sees is a surprise the next time they read the list.
void _tellAlsoOn(BuildContext context, FeatureSwitchPlan plan) {
  if (!plan.value || plan.alsoOn.isEmpty) return;
  final l10n = context.l10n;
  AppSnack.info(
    context,
    l10n.featureAlsoEnabled(plan.alsoOn.map((f) => featureName(l10n, f)).join(', ')),
    replace: true,
  );
}

/// The switched-on features of [enabled] that need [feature] and wait once it is off.
List<WorkspaceFeature> _waitingOn(WorkspaceFeature feature, Set<WorkspaceFeature> enabled) => [
      for (final f in dependentFeatures(feature))
        if (enabled.contains(f)) f,
    ];

/// #4876 -- before [feature] goes off, the switched-on features that need it
/// are named, with what keeps applying of all of them, and the owner decides; true when nothing waits or they confirm.
Future<bool> _confirmWaiting(
  BuildContext context,
  WorkspaceFeature feature,
  Set<WorkspaceFeature> enabled,
) async {
  final waiting = _waitingOn(feature, enabled);
  if (waiting.isEmpty) return true;
  final l10n = context.l10n;
  final names = waiting.map((f) => featureName(l10n, f)).join(', ');
  final keeps = [
    for (final f in [feature, ...waiting])
      if (featureKeptWhileOff(l10n, f, const {}) case final kept?) (name: featureName(l10n, f), sentence: kept),
  ];
  final yes = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const ValueKey('feature-switch-off-dialog'),
      scrollable: true,
      title: Text(l10n.featureSwitchOffTitle(featureName(l10n, feature))),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [
          Text(l10n.featureSwitchOffWaits(names)),
          for (final k in keeps) ...[
            Text(k.name, style: Theme.of(context).textTheme.titleSmall),
            Text(k.sentence),
          ],
        ],
      ),
      actions: [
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
  );
  return yes ?? false;
}

/// Whether the switch of [plan] over [enabled] has a question to ask at all.
bool _asks(FeatureSwitchPlan plan, Set<WorkspaceFeature> enabled) =>
    plan.needsConsent.isNotEmpty || (!plan.value && _waitingOn(plan.feature, enabled).isNotEmpty);

/// The questions a switch asks before it writes: #4876 the switched-on features that wait when it goes off, and
/// #1851 B the experimental features that need a yes when it goes on. True when the person said yes to each;
/// [onDeclined] runs when the experimental opt-in is refused.
Future<bool> _asked(
  BuildContext context,
  FeatureSwitchPlan plan,
  ({
    WorkspaceFeature feature,
    bool value,
    Set<WorkspaceFeature> enabled,
    Map<WorkspaceFeature, FeatureAssessment> assessments,
  }) the, {
  required VoidCallback onDeclined,
}) async {
  final (:feature, :value, :enabled, :assessments) = the;
  final l10n = context.l10n;
  if (!value && !await _confirmWaiting(context, feature, enabled)) return false;
  if (!context.mounted) return false;
  if (plan.needsConsent.isEmpty) return true;
  final yes = await confirmExperimentalOptIn(
    context,
    [for (final f in plan.needsConsent) featureName(l10n, f)],
    stages: [
      for (final f in plan.needsConsent)
        featureMaturityLabel(l10n, featureAssessmentOf(f, assessments: assessments).maturity),
    ],
    alsoOn: [
      for (final f in plan.alsoOn)
        if (f != feature) featureName(l10n, f),
    ],
  );
  if (!yes && context.mounted) onDeclined();
  return yes;
}
