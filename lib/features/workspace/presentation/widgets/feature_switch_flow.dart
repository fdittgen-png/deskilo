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
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../application/feature_switch.dart';
import '../../domain/feature_flags_write.dart';
import '../../domain/feature_lifecycle.dart';
import '../../domain/feature_operation.dart';
import '../../domain/feature_records.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_tasks.dart';
import '../../providers/workspace_providers.dart';
import '../../providers/workspace_schema_providers.dart';
import '../feature_names.dart';
import 'feature_maturity_badge.dart';
import 'feature_needs_dialog.dart';
import 'feature_opt_in_dialog.dart';
import 'feature_switch_off_question.dart';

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
  // #1884 — the task recorder notes the attempt, then the real result. Without a question it is noted before anything is
  // awaited: the recorder looks right after the tap whether its own screen told of it, or the same press stands twice in
  // the recording. A switch that goes off reads first what stays stored, and only then is it known whether it asks.
  final asks =
      plan.needsConsent.isNotEmpty ||
      plan.waiting.isNotEmpty ||
      (!settlesNeeds && plan.alsoOn.isNotEmpty) ||
      (!value && !plan.isNoOp && featuresWithUncountedRecords.contains(feature));
  TaskAttempt? attempt() => taskObserver.attempt(WorkspaceActions.switchFeature,
    target: feature.name,
    payload: {'switch_to': value ? 'on' : 'off'},
  );
  var recorded = asks ? null : attempt();
  if (value) {
    if (asks && !await _asked(context, plan, assessments)) return;
  } else if (!plan.isNoOp && !await _askedOff(context, ref.read(featureRecordsReaderProvider), workspace, plan)) {
    recorded?.resolve(SettingOutcomes.notSaved, payload: const {'refusal': 'declined'});
    return;
  }
  if (!context.mounted) return;
  if (asks) recorded = attempt();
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

/// Whether the feature of [plan] may go off: asked once, with what goes with it and how many records stay stored, as soon as
/// there is either. Without any of it there is no question and the answer is yes.
Future<bool> _askedOff(
  BuildContext context,
  FeatureRecordsReader reader,
  Workspace workspace,
  FeatureSwitchPlan plan,
) async {
  final FeatureSwitchPlan(:feature, :waiting) = plan;
  final records = await readFeatureRecords(reader, workspace.id, [feature, ...waiting]);
  final uncounted = featuresWithUncountedRecords.contains(feature);
  if (waiting.isEmpty && !uncounted && records != null && records.isEmpty) return true;
  if (!context.mounted) return false;
  return confirmFeatureOff(context, feature: feature, waiting: waiting, records: records);
}

/// The one question before a switch goes on: #1851 B the experimental features that need a yes, with all that comes along named in it, or else what comes along alone.
/// True when the person said yes.
Future<bool> _asked(
  BuildContext context,
  FeatureSwitchPlan plan,
  Map<WorkspaceFeature, FeatureAssessment> assessments,
) async {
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
