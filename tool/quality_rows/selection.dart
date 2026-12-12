// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2600 C2 — which test files the quality workflow requires, and which
// shard runs each of them.
//
// The required set is a deterministic walk of `test/` for `*_test.dart`
// — what a bare `flutter test` selects — never a directory list written
// in the workflow. A new root directory, a new feature folder or a stray
// file therefore lands in a shard by RULE and cannot be left unrun; and
// the plan is proved against the walk (ShardPlan.problems) before any
// result is trusted.
//
//   gate       everything outside test/features/ except test/core/, test/app/,
//              test/a11y/ and test/ux/ (lint, tool, i18n, perf and anything a new
//              root folder adds)
//   gate2      test/ux/ (#4252: the gate shard reached its 30-minute limit) and
//              test/app/desk_measures_test.dart (moved from core)
//   money      test/features/money/ files named a..m
//   reservations  test/features/reservations/ (#4746: "money a-m and reservations" hit its
//              30-minute limit three times on 9 Dec 2026), test/a11y/ and
//              test/app/shell/ (moved from core by measured weight)
//   money2     test/features/money/ files named n..z, and me/ and auth/
//   workspace  test/features/workspace/
//   rest       the other feature folders (a new one lands here)
//   core       test/core/, test/app/ and test/features/profile/, except the
//              demo files below and the folders moved to reservations and UX
//
// #3475 step 3 — test/core/demo/ is the heaviest folder of the core shard
// (run 42715962952: 16.1 of its 46 file-minutes, the shard 16 min against
// 9-13 for the others). Its files are split by name, which a new file
// falls on by rule: names before "demo_h" stay in core, "demo_h" up to
// "demo_m" run in gate, and "demo_m" on run in workspace. Measured sums
// after the move: core 33.5, rest 34.9, workspace 34.6, gate 28.3, money
// 31.0, money2 27.5 file-minutes.
//
// #3166 — six shards, split by measured file times (run 41369658767: about
// 10,300 file-seconds; the shard wall clock is about that divided by 2.8):
// each non-gate shard carries about 1,800-2,000 file-seconds, so about 11-12
// minutes of tests and 13-14 with setup, against 17-18 minutes of tests in
// the earlier four. The gate job also carries about 400 s of analysis and
// codegen, so it keeps the fewest tests. money is the one folder that is
// split inside: by the first character of the file's path under it, which a
// new file falls on by rule.
//
// Each file belongs to exactly one shard, and a shard is a list of single
// files: selecting a directory and one of its files would run the file
// twice.
import 'dart:io';

import 'shards.dart';

const gateShard = 'gate';
const gate2Shard = 'gate2';
const moneyShard = 'money';
const reservationsShard = 'reservations';
const money2Shard = 'money2';
const restShard = 'rest';
const workspaceShard = 'workspace';
const coreShard = 'core';

/// #3166 — the folders each shard runs, by measured weight.
const _moneyRoot = 'test/features/money/';

/// The first path under [_moneyRoot] that belongs to money2: names before
/// it run in money, names from it on in money2.
const _moneySplit = 'n';
const _reservationsFolders = ['test/features/reservations/'];
const _money2Folders = ['test/features/me/', 'test/features/auth/'];
const _workspaceFolders = ['test/features/workspace/'];

/// #4252 — the UX walks are the second half of the gate, by folder.
const _uxRoot = 'test/ux/';

/// #3475 — the demo folder of the core shard, split by file name.
const _demoRoot = 'test/core/demo/';
const _demoToGate = 'demo_h';
const _demoToWorkspace = 'demo_m';
/// The heaviest folders of core, moved by measured weight (the 28 full runs
/// up to 11 Dec 2026; one run's streams: core 4,809 file-seconds, 28.7 min of
/// tests, against about 20 for the others, UX 11.9 and reservations 8.0).
/// test/a11y/ (475 s: responsive_matrix, screen_guidelines) and
/// test/app/shell/ (880 s: desk_place_names and the shell walks) run in
/// reservations, test/app/desk_measures_test.dart (138 s) in UX: core about
/// 3,300 file-seconds (about 20 min), reservations about 2,370 (about 15),
/// UX about 2,410 (about 13). A new file under a moved folder follows it.
const _coreToReservations = ['test/a11y/', 'test/app/shell/'];
const _coreToUx = ['test/app/desk_measures_test.dart'];
const _coreRoots = [
  'test/core/',
  'test/app/',
  'test/a11y/',
  'test/features/profile/',
];

/// Every `*_test.dart` under [root]/test, repository-relative, sorted.
List<String> requiredTestFiles({String root = '.'}) {
  final base = Directory('$root/test');
  if (!base.existsSync()) return const [];
  final out = <String>[];
  for (final e in base.listSync(recursive: true, followLinks: false)) {
    if (e is! File || !e.path.endsWith('_test.dart')) continue;
    var rel = e.path.substring(root.length);
    while (rel.startsWith('/')) {
      rel = rel.substring(1);
    }
    out.add(rel);
  }
  return out..sort();
}

/// The shard that runs [path] under the default plan.
String shardOf(String path) {
  bool under(List<String> roots) => roots.any(path.startsWith);
  if (path.startsWith(_demoRoot)) {
    final name = path.substring(_demoRoot.length);
    if (name.compareTo(_demoToWorkspace) >= 0) return workspaceShard;
    if (name.compareTo(_demoToGate) >= 0) return gateShard;
    return coreShard;
  }
  if (under(_coreToReservations)) return reservationsShard;
  if (under(_coreToUx)) return gate2Shard;
  if (under(_coreRoots)) return coreShard;
  if (path.startsWith(_uxRoot)) return gate2Shard;
  if (path.startsWith(_moneyRoot)) {
    return path.substring(_moneyRoot.length).compareTo(_moneySplit) < 0
        ? moneyShard
        : money2Shard;
  }
  if (!path.startsWith('test/features/')) return gateShard;
  if (under(_reservationsFolders)) return reservationsShard;
  if (under(_money2Folders)) return money2Shard;
  if (under(_workspaceFolders)) return workspaceShard;
  return restShard;
}

/// The default plan's shards over [files]. Each must be non-empty: an
/// empty shard is not declared, so it fails closed instead of passing.
List<ShardSpec> defaultShards(Iterable<String> files) {
  final by = <String, List<String>>{
    gateShard: [],
    gate2Shard: [],
    moneyShard: [],
    reservationsShard: [],
    money2Shard: [],
    workspaceShard: [],
    restShard: [],
    coreShard: [],
  };
  for (final f in files) {
    by[shardOf(f)]!.add(f);
  }
  return [for (final e in by.entries) ShardSpec(id: e.key, files: e.value)];
}

/// Names the shell would split or reinterpret; `flutter test` receives
/// the list as separate arguments.
List<String> unsafeNames(Iterable<String> files) => [
  for (final f in files)
    if (RegExp(r'''[\s'"\\$`;&|<>*?(){}\[\]!#~]''').hasMatch(f)) f,
];
