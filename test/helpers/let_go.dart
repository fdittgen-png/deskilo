// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether something is let go shows only after the process has thrown away what nobody holds, and a test cannot ask for
// that: it uses up memory until it has happened.
import 'dart:developer' show reachabilityBarrier;

/// Uses up memory until the process has thrown away what nobody holds, [times] times over. In a widget test it belongs into
/// `tester.runAsync`, because it waits on the real clock.
Future<void> throwAwayWhatNobodyHolds({int times = 3}) async {
  final goal = reachabilityBarrier + times;
  final filler = <List<int>>[];
  while (reachabilityBarrier < goal) {
    // the clean-up needs a pause to finish
    await Future<void>.delayed(Duration.zero);
    filler.add(List.generate(30000, (n) => n));
    if (filler.length > 100) filler.clear();
  }
}
