// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Gives the Demo the chosen date of its test businesses.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/time/clock.dart';
import '../features/workspace/providers/workspace_clock_providers.dart';
import 'demo_workspace_clock.dart';

/// The time of the Demo, which is the moment it was made for, and the dates of its test businesses. The Demo has no server a call could tell its date to.
List<Override> demoWorkspaceClockOverrides(DateTime seededAt) {
  final clocks = DemoWorkspaceClockRepository(now: () => seededAt);
  return [
    realClockProvider.overrideWithValue(FixedClock(seededAt)), clockProvider.overrideWith(clock),
    workspaceClockRepositoryProvider.overrideWith((ref) {
      ref.watch(realClockProvider);
      return clocks;
    }),
    clockHeaderProvider.overrideWithValue(null),
  ];
}
