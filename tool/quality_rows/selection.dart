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
//              root folder adds), and the nested pages and the invoicing walks of
//              test/ux/ (nested_*, invoic*, billing_*)
//   gate2      test/ux/ (#4252: the gate shard reached its 30-minute limit) and
//              test/app/desk_measures_test.dart (moved from core), except the
//              files the other shards name here
//   money      test/features/money/ files named a..m, the desk guards of the
//              money pages (test/ux/desk_guard_money_pages*) and the role walks
//              (test/ux/role_walk_*)
//   reservations  test/features/reservations/ (#4746: "money a-m and reservations" hit its
//              30-minute limit three times on 9 Dec 2026), test/a11y/ and
//              test/app/shell/ (moved from core by measured weight), and the desk
//              guards of the other feature pages and the settings pages
//              (test/ux/desk_guard_rest_pages*, desk_guard_settings_pages*)
//   money2     test/features/money/ files named n..z, me/ and auth/, and the
//              demo walks (test/ux/demo_*)
//   workspace  test/features/workspace/
//   rest       the other feature folders (a new one lands here), and the
//              calendar board (test/app/calendar/, test/core/ui/board/),
//              moved from core by measured memory
//   core       test/core/, test/app/ and test/features/profile/, except the
//              demo files below and the folders moved to reservations, UX and
//              rest
//
// #3475 step 3 — test/core/demo/ is the heaviest folder of the core shard
// (run 42715962952: 16.1 of its 46 file-minutes, the shard 16 min against
// 9-13 for the others). Its files are split by name, which a new file
// falls on by rule: names before "demo_h" stay in core, "demo_h" up to
// "demo_m" run in gate, "demo_m" up to "demo_s" in workspace, and "demo_s"
// up to "demo_studio" in gate again, "demo_studio" on in core. They left workspace on 26 Dec 2026: the runner of workspace
// was down to 900 MB of free memory, that of core kept about 4 GB. In that
// run (51882544595) workspace carried 1,629 test-seconds, 833 of them demo
// files, and core 1,389; the 449 seconds from "demo_s" on give workspace
// 1,180 and core 1,838. Core then fell from 1,846 MB of free memory to 921 in
// batches 300 to 303 and took 18 minutes, while reservations kept 3,989 MB and
// took 11 (run 52015020980): the same files moved on to reservations that day,
// which then kept 699 MB, and core more than 4 GB (run 52021668578). So the two
// share them since 27 Dec: 40 files in reservations, 57 in core.
// Reservations still fell to 810 and 685 MB in batches 307 and 308, while gate
// kept more than 4 GB and took 8 minutes of a train: its 40 files moved there.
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

import 'shard_of.dart';
import 'shards.dart';

export 'shard_of.dart';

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
