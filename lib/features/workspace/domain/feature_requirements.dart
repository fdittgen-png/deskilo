// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a feature needs and what needs it, read from the registry, and what one switch therefore writes.
// Re-exported by workspace_feature.dart, so callers do not change.
import 'workspace_feature.dart';

/// Everything [feature] NEEDS in order to work, nearest parent first (#800).
///
/// The registry has always expressed the hierarchy downwards — a child
/// is ineffective while its parent is off. Read upwards it answers the
/// question an owner actually asks at the switch: "what does this one need?"
List<WorkspaceFeature> requirementChain(WorkspaceFeature feature) {
  final chain = <WorkspaceFeature>[];
  var current = featureManifest[feature]?.requires;
  // The registry is authored by hand; a cycle would hang the UI rather
  // than fail a test, so the visited set makes that impossible.
  final seen = <WorkspaceFeature>{feature};
  while (current != null && seen.add(current)) {
    chain.add(current);
    current = featureManifest[current]?.requires;
  }
  return chain;
}

/// Everything that would stop working if [feature] were switched off —
/// its whole subtree, not just its direct children.
List<WorkspaceFeature> dependentFeatures(WorkspaceFeature feature) => [
      for (final candidate in featureManifest.keys)
        if (candidate != feature && requirementChain(candidate).contains(feature))
          candidate,
    ];

/// What ONE toggle writes (#963): the feature itself and, when it goes
/// on, everything it needs — nothing else. The row is merged on the
/// server, so a screen holding an older copy of the row cannot undo a
/// switch someone (or itself, a moment ago) flipped in between.
Map<WorkspaceFeature, bool> featureFlagsToggleDelta({
  required WorkspaceFeature feature,
  required bool value,
}) => {
      feature: value,
      if (value)
        for (final required in requirementChain(feature)) required: true,
    };

/// The features [featureFlagsToggleDelta] would switch on ALONGSIDE
/// [feature] — empty when its chain is already on. The UI names them, so
/// enabling one thing never silently changes another.
List<WorkspaceFeature> alsoEnabledWith({
  required Set<WorkspaceFeature> raw,
  required WorkspaceFeature feature,
}) =>
    [
      for (final required in requirementChain(feature))
        if (!raw.contains(required)) required,
    ];
