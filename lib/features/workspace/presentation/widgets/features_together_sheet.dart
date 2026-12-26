// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Switch on together" on the page Features: the owner ticks the functions they want among those that are off, and one
// press writes them with what they need, in one write. When the switches moved meanwhile, or the write fails, all of them
// are as they were and the sheet says so. An alpha function still asks its question first.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart' show TaskSize;
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/feature_switch.dart';
import '../../domain/feature_flags_write.dart';
import '../../domain/feature_lifecycle.dart';
import '../../domain/feature_operation.dart';
import '../../domain/workspace.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_process.dart';
import '../../providers/workspace_providers.dart';
import '../feature_copy.dart';
import '../feature_names.dart';
import 'feature_maturity_badge.dart';
import 'feature_needs_dialog.dart';
import 'feature_opt_in_dialog.dart';

/// What the open sheet works on: the business as last read, what it may switch on, and what the owner ticked.
class _Together {
  _Together(this._l10n, this.workspace, {required this.schema, required this.assessments}) {
    read(workspace);
  }

  final AppLocalizations _l10n;

  /// What the server of the business knows, null when that is not known yet.
  final int? schema;

  /// Which functions ask a question first.
  final Map<WorkspaceFeature, FeatureAssessment> assessments;

  Workspace workspace;

  /// The switches the next write is planned on.
  Set<WorkspaceFeature> raw = const {};
  List<WorkspaceFeature> offered = const [];
  final Set<WorkspaceFeature> chosen = {};

  /// Takes [now] as the business: the ticks stay, except on what is on already.
  void read(Workspace now) {
    workspace = now;
    raw = resolveEnabledFeatures(now.featureFlags);
    offered = _offered(_l10n, now, raw, schema);
    chosen.retainAll(offered);
  }
}

/// The functions the owner may tick: off today, offered in the country and known to the server ([schema]).
List<WorkspaceFeature> _offered(AppLocalizations l10n, Workspace workspace, Set<WorkspaceFeature> raw, int? schema) {
  final hidden = notSelectableIn(workspace.countryCode, raw);
  return [
    for (final e in featureManifest.values)
      if (!raw.contains(e.feature) &&
          !hidden.containsKey(e.feature) &&
          featureAvailableIn(e.availableIn, workspace.countryCode) &&
          featureSchemaNote(l10n, e.feature, schema) == null)
        e.feature,
  ];
}

/// Opens "Switch on together" for [workspace]; [schema] is what its server knows, [assessments] which functions ask first.
Future<void> showFeaturesTogether(
  BuildContext context, {
  required Workspace workspace,
  required int? schema,
  required Map<WorkspaceFeature, FeatureAssessment> assessments,
}) async {
  final l10n = context.l10n;
  final together = _Together(l10n, workspace, schema: schema, assessments: assessments);
  final search = TextEditingController();
  await showScopedFormSheet(
    context,
    size: TaskSize.review,
    (ref) => AppFormSheet(
      title: l10n.featuresTogetherTitle,
      submitLabel: together.offered.isEmpty ? null : l10n.processSwitchOn,
      submitKey: const ValueKey('features-together-save'),
      onDispose: search.dispose,
      onSubmit: () => _switchOn(ref, l10n, together),
      builder: (context, refresh) => _fields(l10n, together, search, refresh),
    ),
  );
}

/// The search and one box for each function of [together] that it finds; a ticked one stays in view.
List<Widget> _fields(AppLocalizations l10n, _Together together, TextEditingController search, VoidCallback refresh) {
  final _Together(:offered, :chosen, :assessments) = together;
  if (offered.isEmpty) return [Text(l10n.featuresTogetherNone, key: const ValueKey('features-together-none'))];
  final words = foldForSearch(search.text.trim());
  bool found(WorkspaceFeature f) =>
      chosen.contains(f) || foldForSearch('${featureName(l10n, f)} ${featureDescription(l10n, f)}').contains(words);
  return [
    Text(l10n.featuresTogetherIntro),
    AppTextField(
      key: const ValueKey('features-together-find'),
      controller: search,
      label: l10n.featuresTogetherFind,
      onChanged: (_) => refresh(),
    ),
    for (final f in offered)
      if (found(f))
        CheckboxListTile(
          key: ValueKey('features-together-${f.name}'),
          value: chosen.contains(f),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(featureName(l10n, f)),
          subtitle: Text(featureDescription(l10n, f)),
          secondary: FeatureMaturityBadge(assessment: featureAssessmentOf(f, assessments: assessments)),
          onChanged: (_) {
            if (!chosen.remove(f)) chosen.add(f);
            refresh();
          },
        ),
  ];
}

/// Reads the business of [together] again, so that the next press is planned on what is there now.
Future<void> _readAgain(WidgetRef ref, _Together together) async {
  ref.invalidate(myWorkspacesProvider);
  try {
    final now = await ref.read(myWorkspacesProvider.future);
    now.where((w) => w.id == together.workspace.id).forEach(together.read);
  } on Exception catch (e, st) {
    // the sheet keeps its picture: the next press is refused again rather than written over somebody's change
    TraceLogger.instance.warn('workspace', 'reading the switches again failed', error: e, stackTrace: st);
  }
}

/// Switches what is ticked in [together] on in one write; null when that is done, else what to say.
Future<String?> _switchOn(WidgetRef ref, AppLocalizations l10n, _Together together) async {
  final assessments = together.assessments;
  final features = [
    for (final f in together.offered)
      if (together.chosen.contains(f)) f,
  ];
  if (features.isEmpty) return l10n.featuresTogetherIntro;
  final plan = planFeaturesTogether(
    raw: together.raw,
    features: features,
    needsOptIn: (f) => featureNeedsOptIn(f, assessments: assessments),
    withoutNeeds: needsLeftOut(together.workspace.featureFlags, together.schema),
  );
  if (plan.needsConsent.isNotEmpty) {
    final yes = await confirmExperimentalOptIn(
      ref.context,
      [for (final f in plan.needsConsent) featureName(l10n, f)],
      stages: [
        for (final f in plan.needsConsent)
          featureMaturityLabel(l10n, featureAssessmentOf(f, assessments: assessments).maturity),
      ],
      alsoOn: [for (final f in plan.alsoOn) featureName(l10n, f)],
    );
    if (!yes) return l10n.featuresTogetherIntro;
  } else if (!await confirmFeaturesNeeded(ref.context, features: features, needs: plan.alsoOn)) {
    return l10n.featuresTogetherIntro;
  }
  try {
    await applyFeatureSwitch(ref, workspace: together.workspace, plan: plan);
    return null;
  } on FeatureFlagsConflict catch (e, st) {
    TraceLogger.instance.warn('workspace', 'switching on together conflicted', error: e, stackTrace: st);
    await _readAgain(ref, together);
    return l10n.featureChangedMeanwhile;
  } on FeatureFlagsUnconfirmed catch (e, st) {
    TraceLogger.instance.warn('workspace', 'switching on together unconfirmed', error: e, stackTrace: st);
    return l10n.featureChangeUnconfirmed;
  } on Exception catch (e, st) {
    TraceLogger.instance.error('workspace', 'switching on together failed', error: e, stackTrace: st);
    return l10n.processChangeFailed;
  }
}
