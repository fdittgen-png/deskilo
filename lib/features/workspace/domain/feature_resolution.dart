// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The effective feature set: the stored switches over the registry chain
// (#800) and, since #2454, over the availability of the workspace country;
// and the same chain read for a switch: what a feature needs, what needs it.
// Re-exported by workspace_feature.dart, so callers do not change.
import 'workspace_feature.dart';

/// #3729 — whether an installation's schema offers a feature.
enum FeatureSchemaState {
  /// The feature and every prerequisite are at or below the schema, or none
  /// states a requirement.
  available,

  /// The feature or a prerequisite needs a newer schema than the installation
  /// runs: not offered anywhere.
  withheld,

  /// The installation's schema could not be established, and a requirement is
  /// stated: no block and no false certainty.
  unknown,
}

/// The verdict of [featureSchemaReadiness]: the state, and for a withheld
/// feature the prerequisite that is missing — the feature itself, or the
/// parent of its chain that needs the most.
class FeatureSchemaReadiness {
  const FeatureSchemaReadiness(this.state, {this.missing, this.missingSince});
  final FeatureSchemaState state;
  final WorkspaceFeature? missing;
  final int? missingSince;

  bool get offered => state != FeatureSchemaState.withheld;
}

/// Does an installation running [schema] (null: not established) offer
/// [feature]? A feature is available only when its own requirement AND those
/// of all its `requires` ancestors are met; the answer for a withheld feature
/// names the ancestor with the highest requirement, so an administrator is
/// told what to update towards.
FeatureSchemaReadiness featureSchemaReadiness(
  WorkspaceFeature feature,
  int? schema, {
  Map<WorkspaceFeature, FeatureManifestEntry>? manifest,
}) {
  final entries = manifest ?? featureManifest;
  WorkspaceFeature? missing;
  int? missingSince;
  var stated = false;
  WorkspaceFeature? current = feature;
  while (current != null) {
    final entry = entries[current];
    final since = entry?.since;
    if (since != null) {
      stated = true;
      if (schema != null && schema < since) {
        if (missingSince == null || since > missingSince) {
          missing = current;
          missingSince = since;
        }
      }
    }
    current = entry?.requires;
  }
  if (missing != null) {
    return FeatureSchemaReadiness(
      FeatureSchemaState.withheld,
      missing: missing,
      missingSince: missingSince,
    );
  }
  return FeatureSchemaReadiness(
    stated && schema == null
        ? FeatureSchemaState.unknown
        : FeatureSchemaState.available,
  );
}

/// Applies the hierarchy to a RAW resolved set: a feature stays only
/// while its whole `requires` chain is present. The stored child flag
/// survives a parent toggle — switch the parent back on and the child
/// returns exactly as configured.
///
/// #3729 — [schema], the schema number of the installation hosting the
/// workspace, withholds what that installation is too old for; null (not
/// established) withholds nothing.
Set<WorkspaceFeature> effectiveFeatures(
  Set<WorkspaceFeature> raw, {
  String? country,
  int? schema,
  Map<WorkspaceFeature, FeatureManifestEntry>? manifest,
}) {
  final entries = manifest ?? featureManifest;
  bool chainOn(WorkspaceFeature feature) {
    var current = entries[feature]?.requires;
    while (current != null) {
      if (!raw.contains(current)) return false;
      current = entries[current]?.requires;
    }
    return true;
  }

  return {
    for (final feature in raw)
      if (chainOn(feature) &&
          featureAvailableIn(entries[feature]?.availableIn, country) &&
          featureSchemaReadiness(feature, schema, manifest: entries).offered)
        feature,
  };
}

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

/// The switch that keeps [feature] off among the stored [raw]: [feature]
/// itself, or, when it is stored on, the nearest function it needs that is
/// switched off.
WorkspaceFeature switchKeepingOff(
  Set<WorkspaceFeature> raw,
  WorkspaceFeature feature,
) => raw.contains(feature)
    ? alsoEnabledWith(raw: raw, feature: feature).firstOrNull ?? feature
    : feature;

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

/// The functions that have suppliers: whoever orders needs them as whoever records an expense does, so one of the two
/// is enough. The server's `supplier_guard` asks the same.
const List<WorkspaceFeature> supplierFeatures = [WorkspaceFeature.supplyExpenses, WorkspaceFeature.purchases];

/// Whether a business with [features] switched on has suppliers; the right to open them is asked apart.
bool suppliersOpenWith(Set<WorkspaceFeature> features) => supplierFeatures.any(features.contains);
