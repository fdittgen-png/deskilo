// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which shard runs a test file, by rule (the split and its measurements are
// documented in selection.dart). Kept free of packages and dart:io, so the
// change classifier and the scope calculator (tool/quality_scope.dart) run
// it with a bare `dart <file>` in a checkout that has no resolved packages.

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
// #5778 — batches 338–340: median 17m32s for rest, 12m48s for
// reservations. Move 218 recorded file-seconds to the lighter runner.
const _reservationsFolders = [
  'test/features/reservations/',
  'test/features/sessions/',
  'test/features/stock/',
];
const _money2Folders = ['test/features/me/', 'test/features/auth/'];
const _workspaceFolders = ['test/features/workspace/'];

/// #4252 — the UX walks are the second half of the gate, by folder.
const _uxRoot = 'test/ux/';

/// The files of test/ux/ that run beside the lighter shards, by path prefix.
/// Measured on 22 Dec 2026, with the page guards of money, of the other feature
/// pages and of the settings pages already moved, UX still carried 2,274
/// test-seconds against 800 to 1,229 for the others. With the role walks
/// (300 s) in money, the demo walks (381 s) in money2, and the nested pages and
/// the invoicing walks (258 s) in gate, UX carries 1,336 and the busiest of the
/// others 1,276. A new file follows its prefix.
///
/// The demo walks run in gate since 28 Dec 2026: money2 runs two processes
/// for its memory and took 22 minutes with them (504 test-seconds in 40
/// files), gate took 12 with more than 4 GB free. Reservations took 11, but
/// the demo tests of core had brought it down to 685 MB before.
///
/// #5778 — the role walks return to UX (301 recorded file-seconds).
/// In batches 338–340 money took a median 19m01s and UX 12m40s.
const _uxToMoney = ['test/ux/desk_guard_money_pages'];
const _uxToGate = [
  'test/ux/demo_',
  'test/ux/nested_',
  'test/ux/invoic',
  'test/ux/billing_',
];
const _uxToReservations = [
  'test/ux/desk_guard_rest_pages',
  'test/ux/desk_guard_settings_pages',
];

/// #3475 — the demo folder of the core shard, split by file name: the names
/// before [_demoToGate] and from [_demoBackToCore] on stay in core. The names
/// between are spread by measured memory: all files from [_demoBackToGate]
/// on take about 3 GB of a runner, so one shard cannot hold them all. In core
/// they left 921 MB free (batch 303, 26 Dec 2026), in reservations 699 MB (run
/// 52021668578), while the other of the two kept about 4 GB each time. Split
/// between the two, reservations still fell to 810 and 685 MB (batches 307 and
/// 308), so its part runs in gate since 27 Dec, which kept more than 4 GB.
const _demoRoot = 'test/core/demo/';
const _demoToGate = 'demo_h';
const _demoToWorkspace = 'demo_m';
const _demoBackToGate = 'demo_s';
const _demoBackToCore = 'demo_studio';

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

/// The tests of the calendar board, moved by measured memory: with them, three
/// processes left the runner of core 594 MB at its lowest on 24 Dec 2026, while
/// the runner of the other features stayed above 4 GB in the same runs.
const _coreToRest = ['test/app/calendar/', 'test/core/ui/board/'];
const _coreRoots = [
  'test/core/',
  'test/app/',
  'test/a11y/',
  'test/features/profile/',
];

/// The shard that runs [path] under the default plan.
String shardOf(String path) {
  bool under(List<String> roots) => roots.any(path.startsWith);
  if (path.startsWith(_demoRoot)) {
    final name = path.substring(_demoRoot.length);
    if (name.compareTo(_demoBackToCore) >= 0) return coreShard;
    if (name.compareTo(_demoBackToGate) >= 0) return gateShard;
    if (name.compareTo(_demoToWorkspace) >= 0) return workspaceShard;
    if (name.compareTo(_demoToGate) >= 0) return gateShard;
    return coreShard;
  }
  if (under(_coreToReservations)) return reservationsShard;
  if (under(_coreToUx)) return gate2Shard;
  if (under(_coreToRest)) return restShard;
  if (under(_coreRoots)) return coreShard;
  if (under(_uxToMoney)) return moneyShard;
  if (under(_uxToGate)) return gateShard;
  if (under(_uxToReservations)) return reservationsShard;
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
