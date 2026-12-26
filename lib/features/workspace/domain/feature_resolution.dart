// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The effective feature set: the stored switches over the registry chain
// (#800) and, since #2454, over the availability of the workspace country;
// and the same chain read for a switch: what a feature needs, what needs it.
// Re-exported by workspace_feature.dart, so callers do not change.
import 'package:meta/meta.dart';

import 'workspace_feature.dart';

/// What the key of the mark adds to the key of a function: `sessionPassesWithoutNeeds: true` beside the switches says
/// that this business worked with the function before its needs were known, while the owner has one of them switched off.
/// Until the owner answers, the needs of this one function are not asked. The server writes the mark and takes it away.
const featureWithoutNeedsSuffix = 'WithoutNeeds';

/// The number of the migration from which a server asks for the needs of a function beside its parent. An installation
/// below it switches nothing off for a need, so neither does the app.
@visibleForTesting
const featureNeedsSince = 1409;

/// The functions whose needs a business with the stored [flags] works without, by their mark ([featureWithoutNeedsSuffix]).
Set<WorkspaceFeature> featuresWithoutNeeds(Map<String, Object?> flags) => {
      for (final entry in featureManifest.values)
        if (entry.alsoNeeds.isNotEmpty && flags['${entry.feature.dbKey}$featureWithoutNeedsSuffix'] == true) entry.feature,
    };

/// The keys of [flags] that a file carries. The mark of a business that works without a need is its own state: a file never
/// takes it to another one.
List<String> switchKeysForFile(Map<String, Object?> flags) => [
  for (final key in flags.keys)
    if (!key.endsWith(featureWithoutNeedsSuffix)) key,
];

/// The functions whose needs are not asked for a business with the stored [flags] on an installation that runs [schema]:
/// the marked ones, or all of them where the installation is older than the needs or its number is not known.
Set<WorkspaceFeature> needsLeftOut(Map<String, Object?> flags, int? schema) =>
    schema != null && schema >= featureNeedsSince
        ? featuresWithoutNeeds(flags)
        : {
            for (final entry in featureManifest.values)
              if (entry.alsoNeeds.isNotEmpty) entry.feature,
          };

/// What [feature] stands on directly: its parent, then its needs unless it is one of [withoutNeeds]. Every reading of the
/// registry upwards goes through here.
Iterable<WorkspaceFeature> _standsOn(
  WorkspaceFeature feature,
  Map<WorkspaceFeature, FeatureManifestEntry> entries,
  Set<WorkspaceFeature> withoutNeeds,
) {
  final entry = entries[feature];
  return [?entry?.requires, if (!withoutNeeds.contains(feature)) ...?entry?.alsoNeeds];
}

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
/// of everything it stands on are met; the answer for a withheld feature
/// names the one with the highest requirement, so an administrator is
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
  for (final current in [feature, ...requirementChain(feature, manifest: entries)]) {
    final since = entries[current]?.since;
    if (since != null) {
      stated = true;
      if (schema != null && schema < since) {
        if (missingSince == null || since > missingSince) {
          missing = current;
          missingSince = since;
        }
      }
    }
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
/// while its parent and each of its needs are present, and the same holds
/// for each of those. The stored child flag survives a parent toggle —
/// switch the parent back on and the child returns exactly as configured.
/// The needs of the functions in [withoutNeeds] are not asked: [needsLeftOut]
/// says which, for a business.
///
/// #3729 — [schema], the schema number of the installation hosting the
/// workspace, withholds what that installation is too old for; null (not
/// established) withholds nothing.
Set<WorkspaceFeature> effectiveFeatures(
  Set<WorkspaceFeature> raw, {
  String? country,
  int? schema,
  Map<WorkspaceFeature, FeatureManifestEntry>? manifest,
  Set<WorkspaceFeature> withoutNeeds = const {},
}) {
  final entries = manifest ?? featureManifest;
  final known = <WorkspaceFeature, bool>{};
  // the answer of each function is kept: many stand on the same few, and this is read at every build of a page
  bool works(WorkspaceFeature feature) {
    final before = known[feature];
    if (before != null) return before;
    known[feature] = false; // one that comes back to itself is off, never a loop
    return known[feature] = raw.contains(feature) && _standsOn(feature, entries, withoutNeeds).every(works);
  }

  return {
    for (final feature in raw)
      if (works(feature) &&
          featureAvailableIn(entries[feature]?.availableIn, country) &&
          featureSchemaReadiness(feature, schema, manifest: entries).offered)
        feature,
  };
}

/// Everything [feature] NEEDS in order to work: its parent and its needs first, then what those stand on, each once.
///
/// The registry has always expressed the hierarchy downwards — a child
/// is ineffective while its parent is off. Read upwards it answers the
/// question an owner actually asks at the switch: "what does this one need?"
///
/// The needs of the functions in [withoutNeeds] are left out, as in [effectiveFeatures].
List<WorkspaceFeature> requirementChain(
  WorkspaceFeature feature, {
  Map<WorkspaceFeature, FeatureManifestEntry>? manifest,
  Set<WorkspaceFeature> withoutNeeds = const {},
}) {
  final entries = manifest ?? featureManifest;
  final chain = <WorkspaceFeature>[];
  // The registry is authored by hand; a cycle would hang the UI rather
  // than fail a test, so the visited set makes that impossible.
  final seen = <WorkspaceFeature>{feature};
  for (var level = [feature]; level.isNotEmpty;) {
    level = [
      for (final current in level)
        for (final above in _standsOn(current, entries, withoutNeeds))
          if (seen.add(above)) above,
    ];
    chain.addAll(level);
  }
  return chain;
}

/// Everything that would stop working if [feature] were switched off —
/// its whole subtree and whatever needs it from elsewhere, not just its
/// direct children. [withoutNeeds] as in [requirementChain].
List<WorkspaceFeature> dependentFeatures(
  WorkspaceFeature feature, {
  Set<WorkspaceFeature> withoutNeeds = const {},
}) => [
      for (final candidate in featureManifest.keys)
        if (candidate != feature && requirementChain(candidate, withoutNeeds: withoutNeeds).contains(feature))
          candidate,
    ];

/// What ONE toggle writes (#963): the feature itself and, when it goes
/// on, everything it needs — nothing else. The row is merged on the
/// server, so a screen holding an older copy of the row cannot undo a
/// switch someone (or itself, a moment ago) flipped in between.
Map<WorkspaceFeature, bool> featureFlagsToggleDelta({
  required WorkspaceFeature feature,
  required bool value,
  Set<WorkspaceFeature> withoutNeeds = const {},
}) => {
      feature: value,
      if (value)
        for (final required in requirementChain(feature, withoutNeeds: withoutNeeds)) required: true,
    };

/// The switch that keeps [feature] off among the stored [raw]: [feature]
/// itself, or, when it is stored on, the nearest function it needs that is
/// switched off.
WorkspaceFeature switchKeepingOff(
  Set<WorkspaceFeature> raw,
  WorkspaceFeature feature, {
  Set<WorkspaceFeature> withoutNeeds = const {},
}) => raw.contains(feature)
    ? alsoEnabledWith(raw: raw, feature: feature, withoutNeeds: withoutNeeds).firstOrNull ?? feature
    : feature;

/// The features [featureFlagsToggleDelta] would switch on ALONGSIDE
/// [feature] — empty when its chain is already on. The UI names them, so
/// enabling one thing never silently changes another.
List<WorkspaceFeature> alsoEnabledWith({
  required Set<WorkspaceFeature> raw,
  required WorkspaceFeature feature,
  Set<WorkspaceFeature> withoutNeeds = const {},
}) =>
    [
      for (final required in requirementChain(feature, withoutNeeds: withoutNeeds))
        if (!raw.contains(required)) required,
    ];

/// The functions that have suppliers: whoever orders needs them as whoever records an expense does, so one of the two
/// is enough. The server's `supplier_guard` asks the same.
const List<WorkspaceFeature> supplierFeatures = [WorkspaceFeature.supplyExpenses, WorkspaceFeature.purchases];

/// Whether a business with [features] switched on has suppliers; the right to open them is asked apart.
bool suppliersOpenWith(Set<WorkspaceFeature> features) => supplierFeatures.any(features.contains);
