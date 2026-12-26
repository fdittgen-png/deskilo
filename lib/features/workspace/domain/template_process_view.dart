// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1330 — a template's feature change-set, read in business terms.
//
// A template carries feature keys (that payload stays as it is: #1276);
// what an owner previews is the business process each flip belongs to.
// This derives that view from the change-set and the one process
// registry the Features screen uses. It introduces no second taxonomy
// and no second payload: a process is where a flip is SHOWN, never
// something the template stores.
import 'workspace_feature.dart';
import 'workspace_process.dart';

/// One flip, under its home.
class ProcessFeatureChange {
  const ProcessFeatureChange({
    required this.feature,
    required this.enabled,
    this.subprocessKey,
  });

  final WorkspaceFeature feature;
  final bool enabled;

  /// Null for a reserved capability no subprocess lists (see
  /// [internalCapabilities]).
  final String? subprocessKey;
}

/// The flips of one process, in registry order.
class ProcessChangeGroup {
  const ProcessChangeGroup({required this.processKey, required this.changes});

  /// Null for the reserved capabilities.
  final String? processKey;
  final List<ProcessFeatureChange> changes;

  int get onCount => changes.where((c) => c.enabled).length;
  int get offCount => changes.length - onCount;
}

/// Groups [featureChanges] (`dbKey -> on`) by process, processes and
/// their flips in registry order, the reserved capabilities last. A key
/// that is not a [WorkspaceFeature] is a newer server's and is left out.
List<ProcessChangeGroup> processViewOf(
  Map<String, bool> featureChanges, {
  List<WorkspaceProcess> processes = workspaceProcesses,
  Map<WorkspaceFeature, String> internal = internalCapabilities,
}) {
  final byName = WorkspaceFeature.values.asNameMap();
  final pending = <WorkspaceFeature, bool>{
    for (final e in featureChanges.entries) ?byName[e.key]: e.value,
  };
  final out = <ProcessChangeGroup>[];
  for (final process in processes) {
    final changes = <ProcessFeatureChange>[];
    for (final sub in process.subprocesses) {
      for (final f in sub.capabilities) {
        final on = pending.remove(f);
        if (on == null) continue;
        changes.add(
          ProcessFeatureChange(feature: f, enabled: on, subprocessKey: sub.key),
        );
      }
    }
    if (changes.isNotEmpty) {
      out.add(ProcessChangeGroup(processKey: process.key, changes: changes));
    }
  }
  final rest = <ProcessFeatureChange>[];
  for (final f in WorkspaceFeature.values) {
    final on = pending[f];
    if (on != null) rest.add(ProcessFeatureChange(feature: f, enabled: on));
  }
  if (rest.isNotEmpty) {
    out.add(ProcessChangeGroup(processKey: null, changes: rest));
  }
  return out;
}

/// #1657 — the features a change-set switches ON whose prerequisite
/// (its parent, or one of its `alsoNeeds`) would still be off afterwards, each
/// with the prerequisite that blocks it. Such a feature is not working,
/// and the preview says so instead of advertising it.
///
/// [changes] is every selected group's flips together (`dbKey -> on`);
/// [currentOn] is what the workspace has on now. A feature's resulting
/// state is its flip when there is one, its current state otherwise.
Map<WorkspaceFeature, WorkspaceFeature> unmetPrerequisites(
  Map<String, bool> changes,
  Set<WorkspaceFeature> currentOn, {
  Map<WorkspaceFeature, FeatureManifestEntry> manifest = featureManifest,
}) {
  final byName = WorkspaceFeature.values.asNameMap();
  final flips = <WorkspaceFeature, bool>{
    for (final e in changes.entries) ?byName[e.key]: e.value,
  };
  bool onAfter(WorkspaceFeature f) => flips[f] ?? currentOn.contains(f);
  return {
    for (final e in flips.entries)
      if (e.value)
        e.key: ?[?manifest[e.key]?.requires, ...?manifest[e.key]?.alsoNeeds].where((n) => !onAfter(n)).firstOrNull,
  };
}

/// #2454 — the features a change-set switches ON that the workspace's
/// [country] cannot have (their `availableIn` excludes it): the preview says
/// so instead of announcing a feature that would do nothing there. The flag
/// is still written as configured, and works if the country ever matches.
Set<WorkspaceFeature> unavailableInCountry(
  Map<String, bool> changes,
  String? country,
) {
  final byName = WorkspaceFeature.values.asNameMap();
  final out = <WorkspaceFeature>{};
  for (final e in changes.entries) {
    final feature = byName[e.key];
    if (feature == null || !e.value) continue;
    if (!featureAvailableIn(featureManifest[feature]?.availableIn, country)) {
      out.add(feature);
    }
  }
  return out;
}
