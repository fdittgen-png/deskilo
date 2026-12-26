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
import '../../providers/workspace_schema_providers.dart';
import '../feature_names.dart';
import '../feature_when_off_copy.dart';
import 'feature_maturity_badge.dart';
import 'feature_needs_dialog.dart';
import 'feature_opt_in_dialog.dart';

/// Switches [feature] to [value] for [workspace]: asks what has to be asked, writes it, and says what became of it.
/// [assessments] decide which features ask for consent, the app's own unless a caller holds others.
///
/// A feature that is on already is switched on again only by the line of a business that works without one of its needs
/// ([featuresWithoutNeeds]): that switches the needs on. Their names stand on its button, so they are not asked a second
/// time; an experimental one is.
Future<void> switchWorkspaceFeature(
  BuildContext context,
  WidgetRef ref, {
  required Workspace workspace,
  required WorkspaceFeature feature,
  required bool value,
  Map<WorkspaceFeature, FeatureAssessment> assessments = featureAssessments,
}) async {
  final raw = resolveEnabledFeatures(workspace.featureFlags);
  final settlesNeeds = value && raw.contains(feature);
  final leftOut = needsLeftOut(workspace.featureFlags, ref.read(currentWorkspaceSchemaProvider));
  // #800 — switching one ON switches on everything it NEEDS.
  //
  // A switch that can be flipped green while the feature stays absent
  // is the worst kind of setting: the owner has configured the thing
  // and the app disagrees, with nothing on screen to explain it.
  // #1851 B — the preview and the exact write it stands for: what comes
  // on with it, which experimental features need a yes, and the
  // read-set the write is conditioned on.
  final plan = planFeatureSwitch(
    raw: raw,
    feature: feature,
    value: value,
    needsOptIn: (f) => featureNeedsOptIn(f, assessments: assessments),
    withoutNeeds: settlesNeeds ? leftOut.difference({feature}) : leftOut,
  );
  final l10n = context.l10n;
  // Without a question nothing is awaited: the attempt has to be noted before the recorder looks whether the tap
  // was already told by its own screen, or the same press stands twice in the recording.
  final asks = plan.needsConsent.isNotEmpty || plan.waiting.isNotEmpty || (!settlesNeeds && plan.alsoOn.isNotEmpty);
  if (asks && !await _asked(context, plan, assessments)) {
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
}

/// #4876 -- before the feature of [plan] goes off, the switched-on features that need it
/// are named, with what keeps applying of all of them, and the owner decides; true when they confirm.
Future<bool> _confirmWaiting(BuildContext context, FeatureSwitchPlan plan) async {
  final FeatureSwitchPlan(:feature, :waiting) = plan;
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

/// The one question a switch asks before it writes: #4876 the switched-on features that wait when it goes off, #1851 B
/// the experimental features that need a yes, with all that comes along named in it, or else what comes along alone.
/// True when the person said yes.
Future<bool> _asked(
  BuildContext context,
  FeatureSwitchPlan plan,
  Map<WorkspaceFeature, FeatureAssessment> assessments,
) async {
  if (!plan.value) return _confirmWaiting(context, plan);
  if (plan.needsConsent.isEmpty) return confirmFeaturesNeeded(context, features: [plan.feature], needs: plan.alsoOn);
  final l10n = context.l10n;
  final yes = await confirmExperimentalOptIn(
    context,
    [for (final f in plan.needsConsent) featureName(l10n, f)],
    stages: [
      for (final f in plan.needsConsent)
        featureMaturityLabel(l10n, featureAssessmentOf(f, assessments: assessments).maturity),
    ],
    alsoOn: [
      for (final f in plan.alsoOn)
        if (f != plan.feature) featureName(l10n, f),
    ],
  );
  if (!yes && context.mounted) taskObserver.step(WorkspaceActions.declineOptIn);
  return yes;
}
