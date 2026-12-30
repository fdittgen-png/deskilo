// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the owner does with the date of a test business: choose it, run the days in between, go back. The clock is read again after
// each, whatever came of it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/workspace_clock.dart';
import '../providers/workspace_clock_providers.dart';

/// How far a run of days is; the last answer of the server, once there is one.
typedef DaysOnTheWay = ({int total, WorkspaceClock? last, bool halting});

/// Runs and changes the date of one business. Its state is the run on the way; null: nothing happens now.
class SystemDateCommands extends Notifier<DaysOnTheWay?> {
  SystemDateCommands(this.workspaceId);

  final String workspaceId;

  @override
  DaysOnTheWay? build() => null;

  WorkspaceClockRepository get _server => ref.read(workspaceClockRepositoryProvider);

  /// Chooses the [local] date and time, then runs the days up to it.
  Future<void> choose(DateTime local, {required int revision, required bool runs, ClockHour? hour}) => _then(0, () async {
    final chosen = await _server.choose(workspaceId, local, revision: revision, runs: runs, hour: hour);
    await _read(); // the next call must say the new revision
    await _days(chosen.daysLeft);
  });

  /// Runs the [days] that wait, a stopped one again first.
  Future<void> goOn(int days) => _then(days, () => _days(days));

  /// Lets the day that is being run end and starts no other.
  void halt() {
    if (state case (:final total, :final last, halting: _)?) state = (total: total, last: last, halting: true);
  }

  /// Gives the business real time again.
  Future<void> reset({required int revision}) => _then(0, () => _server.reset(workspaceId, revision: revision));

  /// One call for each day, until none is left, one stops or the owner says halt.
  Future<void> _days(int days) async {
    if (days == 0) return;
    state = (total: days, last: null, halting: false);
    var left = days;
    while (ref.mounted && !(state?.halting ?? true)) {
      final now = await _server.runDay(workspaceId);
      if (!ref.mounted) return;
      state = (total: days, last: now, halting: state?.halting ?? true);
      if (now.stopped != null || now.daysLeft == 0 || now.daysLeft >= left) return;
      left = now.daysLeft;
      await _read(); // the day that ran is a change of the date as well
    }
  }

  /// Holds the page while [action] is on the way, then reads the clock.
  Future<void> _then(int total, Future<void> Function() action) async {
    state = (total: total, last: null, halting: false);
    try {
      await action();
    } finally {
      if (ref.mounted) {
        await _read().whenComplete(() => ref.mounted ? state = null : null);
      }
    }
  }

  /// Reads the clock again and notes that this device knows its date.
  Future<void> _read() async {
    final read = await ref.refresh(workspaceClockProvider(workspaceId).future);
    if (!ref.mounted) return;
    ref.read(clockHeaderProvider); // at once and not with the next frame: a call may follow right away
    if (read != null) ref.read(seenClockRevisionProvider(workspaceId).notifier).saw(read.clock.revision);
  }
}

/// The run of days of a business and what starts and stops it.
final systemDateCommandsProvider = NotifierProvider.family<SystemDateCommands, DaysOnTheWay?, String>(SystemDateCommands.new);
