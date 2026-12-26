// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) — choosing a level per process changes the space's
// features, and only for the processes whose level the owner changed: a
// recommendation never switches off what a process the owner left alone
// already uses. The change is written against its read-set, like every
// feature write (0245), so a concurrent change is refused, not overwritten.
import 'setup_levels.dart';
import 'workspace_feature.dart';
import 'workspace_process.dart';

/// #3300 — whether [country] offers [f]: a level never switches on (or
/// off) a feature the space's country does not offer, and such a feature
/// never holds a level back; its stored switch is kept as it is.
bool _offered(WorkspaceFeature f, String? country) =>
    featureAvailableIn(featureManifest[f]?.availableIn, country);

/// Whether a level can switch [f] on: the [country] offers it, and the owner finds it among the switches. Any other one
/// is never written by a choice and never holds a level back.
bool _switchable(WorkspaceFeature f, String? country) =>
    !internalCapabilities.containsKey(f) && !notOfferedYet.containsKey(f) && _offered(f, country);

/// Each process's level as the stored features say: the highest level
/// whose features and those of every level below it are all on.
SetupLevelVector currentSetupLevels(
  Set<WorkspaceFeature> on, {
  String? country,
}) => {
  for (final MapEntry(key: process, value: levels) in setupLevels.entries)
    process: () {
      var reached = levels.first.id;
      for (final level in levels) {
        if (!on.containsAll(
          level.features.where((f) => _switchable(f, country)),
        )) {
          break;
        }
        reached = level.id;
      }
      return reached;
    }(),
};

/// #3704 -- an addition as the stored features say: every feature on, none, or some (a custom choice, never collapsed).
enum SetupAdditionState { on, off, partial }

/// Each addition's state as the stored features [on] say; a feature no choice can switch on in [country] does not count.
Map<String, SetupAdditionState> currentSetupAdditions(
  Set<WorkspaceFeature> on, {
  String? country,
}) => {
  for (final a in setupAdditions)
    a.id: () {
      final offered = a.features.where((f) => _switchable(f, country)).toList();
      final have = offered.where(on.contains).length;
      return have == 0
          ? SetupAdditionState.off
          : have == offered.length
          ? SetupAdditionState.on
          : SetupAdditionState.partial;
    }(),
};

/// #3704 -- the additions the owner switched, added to [delta]: only one whose request differs from its state takes part,
/// so an untouched or custom addition keeps every feature as stored; one switched on whose parent stays off is no change,
/// its addition in conflict (the parents it needs first).
({
  Map<SetupAddition, bool> asked,
  Map<String, List<WorkspaceFeature>> conflicts,
})
_additionsInto(
  ({Set<WorkspaceFeature> on, Set<WorkspaceFeature> off}) delta, {
  required Set<WorkspaceFeature> stored,
  required Map<String, bool> additions,
  String? country,
}) {
  final now = currentSetupAdditions(stored, country: country);
  final asked = {
    for (final MapEntry(key: id, value: want) in additions.entries)
      if (setupAdditionOf(id) case final a?
          when now[id] !=
              (want ? SetupAdditionState.on : SetupAdditionState.off))
        a: want,
  };
  for (final MapEntry(key: a, value: want) in asked.entries) {
    (want ? delta.on : delta.off).addAll(a.features);
  }
  final after = {...stored, ...delta.on}..removeAll(delta.off);
  final conflicts = <String, List<WorkspaceFeature>>{};
  // an addition may rest on another one (the teachers' rooms on the classes): one that is refused can refuse the next,
  // so the round is repeated until it finds nothing new
  for (var found = true; found;) {
    found = false;
    for (final MapEntry(key: a, value: want) in asked.entries) {
      if (!want || conflicts.containsKey(a.id)) continue;
      final missing = _missingParents(a, after, country: country);
      if (missing.isEmpty) continue;
      conflicts[a.id] = missing;
      final refused = a.features.where((f) => !stored.contains(f)).toSet();
      delta.on.removeAll(refused);
      after.removeAll(refused);
      found = true;
    }
  }
  return (asked: asked, conflicts: conflicts);
}

/// The parents outside [a] its features need that [after] leaves off, and the features of the level of its process
/// that [a] needs (and of the levels below it) that [after] leaves off, unless [after] keeps its
/// [SetupAddition.orFeature] on. The lowest level of a process is no condition: no business stands below it. Returns
/// them in that order; empty when the addition can be applied.
List<WorkspaceFeature> _missingParents(
  SetupAddition a,
  Set<WorkspaceFeature> after, {
  String? country,
}) {
  // the server refuses an addition whose process stays below the level it needs (a gap), whatever the feature
  // parents say, unless the feature standing in for that level stays on: the door tablet needs bookings at "simple"
  // or sessions on, as setup_levels_plan says
  final standsIn = a.orFeature != null && after.contains(a.orFeature);
  final levels = standsIn ? const <SetupLevel>[] : setupLevels[a.process] ?? const <SetupLevel>[];
  final upTo = levels.indexWhere((l) => l.id == a.needs);
  // a business that switched one feature of the lowest level off (forwarding a message) still stands at that level, for
  // the server too: asking for it here would refuse client records for a reason that has nothing to do with them
  final asked = upTo < 1 ? const <SetupLevel>[] : levels.take(upTo + 1);
  return {
    for (final f in a.features)
      if (featureManifest[f]?.requires case final parent?
          when !a.features.contains(parent) && !after.contains(parent))
        parent,
    for (final level in asked)
      for (final f in level.features)
        if (!after.contains(f) && !a.features.contains(f) && _switchable(f, country)) f,
  }.toList();
}

/// What choosing [chosen] over [current] writes.
class SetupLevelChange {
  const SetupLevelChange({
    required this.processes,
    required this.switchOn,
    required this.switchOff,
    required this.flags,
    required this.expected,
    this.levels = const {},
    this.additions = const {},
    this.conflicts = const {},
    this.waiting = const {},
  });

  /// #3704 -- each addition the owner switched, on or off.
  final Map<String, bool> additions;

  /// #3704 -- each addition switched on whose feature needs a parent that stays off: shown, never applied
  /// (addition id -> the features it would need first).
  final Map<String, List<WorkspaceFeature>> conflicts;

  /// The processes whose level changes.
  final Set<SetupProcess> processes;

  /// #3283 — the level each changed process moves to, in process order:
  /// the review says what each lets the business do.
  final Map<SetupProcess, String> levels;

  /// The features it switches on and off, in registry order.
  final List<WorkspaceFeature> switchOn;
  final List<WorkspaceFeature> switchOff;

  /// Those of [switchOn] that stay off for now, each with what it waits for: its switch is stored on, and it comes on by
  /// itself once that is chosen.
  final Map<WorkspaceFeature, List<WorkspaceFeature>> waiting;

  /// What the business gets at once: [switchOn] without those [waiting].
  List<WorkspaceFeature> get comesOn => [
    for (final f in switchOn)
      if (!waiting.containsKey(f)) f,
  ];

  /// The delta to write, keyed by `dbKey`, and the read-set it rests on.
  final Map<String, bool> flags;
  final Map<String, bool> expected;

  bool get isEmpty => flags.isEmpty;
}

/// The change from [current] to [chosen], given the RAW stored [stored]
/// features: only processes whose level differs take part, and the [lowered]
/// ones, which the owner just said no to. A business with half a level on
/// stands at the level below it, so for it a no would otherwise change nothing
/// and leave that half on.
SetupLevelChange planSetupLevels({
  required Set<WorkspaceFeature> stored,
  required SetupLevelVector current,
  required SetupLevelVector chosen,
  String? country,
  Map<String, bool> additions = const {},
  Set<SetupProcess> lowered = const {},
}) {
  final changed = {
    for (final MapEntry(key: process, value: level) in chosen.entries)
      if (current[process] != level ||
          (lowered.contains(process) && setupFeatureDelta({process: level}).off.any(stored.contains)))
        process,
  };
  final delta = setupFeatureDelta({for (final p in changed) p: chosen[p]!});
  final (:asked, :conflicts) = _additionsInto(
    delta,
    stored: stored,
    additions: additions,
    country: country,
  );
  final on = [
    for (final f in WorkspaceFeature.values)
      if (delta.on.contains(f) && !stored.contains(f) && _switchable(f, country))
        f,
  ];
  final off = [
    for (final f in WorkspaceFeature.values)
      if (delta.off.contains(f) && stored.contains(f) && _offered(f, country))
        f,
  ];
  final after = {...stored, ...on}..removeAll(off);
  return SetupLevelChange(
    waiting: {
      for (final f in on)
        if (alsoEnabledWith(raw: after, feature: f) case final missing when missing.isNotEmpty) f: missing,
    },
    processes: changed,
    levels: {
      for (final p in SetupProcess.values)
        if (changed.contains(p)) p: chosen[p]!,
    },
    switchOn: on,
    switchOff: off,
    additions: {
      for (final MapEntry(key: a, value: want) in asked.entries)
        if (!conflicts.containsKey(a.id)) a.id: want,
    },
    conflicts: conflicts,
    flags: {
      for (final f in on) f.dbKey: true,
      for (final f in off) f.dbKey: false,
    },
    expected: {
      for (final f in [...on, ...off]) f.dbKey: stored.contains(f),
    },
  );
}
