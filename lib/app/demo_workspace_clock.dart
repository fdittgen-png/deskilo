// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The chosen date in the Demo: the same page over a server that lives in memory. Its days run without anything falling due.
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:timezone/timezone.dart' as tz;

import '../core/time/clock.dart';
import '../core/time/zone_database.dart';
import '../features/workspace/domain/workspace_clock.dart';
import '../features/workspace/providers/workspace_clock_providers.dart';

/// The jobs of a day, as the server names them.
const _jobs = ['deskilo-billing-invoices', 'deskilo-member-terms', 'deskilo-expense-schedules', 'deskilo-payment-reminders'];

/// Holds the date of each test business of the Demo, and stands in for the server in tests.
class DemoWorkspaceClockRepository implements WorkspaceClockRepository {
  DemoWorkspaceClockRepository({required this.now, this.timezone = 'Europe/Paris'});

  /// Real time.
  final DateTime Function() now;
  final String timezone;
  final _clocks = <String, WorkspaceClock>{};
  final _days = <String, List<ClockDayJob>>{};
  final _changes = <String, List<ClockChange>>{};

  tz.Location get _zone {
    loadTimeZones();
    return tz.getLocation(timezone);
  }

  /// The clock of a business, real until somebody chooses.
  WorkspaceClock _of(String id) => _clocks[id] ?? _clock(id, revision: 0, at: now());

  WorkspaceClock _clock(String id, {required int revision, required DateTime at, DateTime? chosen, bool runs = false, int left = 0}) =>
      WorkspaceClock(
        workspaceId: id, revision: revision, timezone: timezone, now: at, realNow: now(), chosenAt: chosen, runs: runs, daysLeft: left,
        staysTest: revision > 0, mayChange: true,
      );

  /// How many midnights lie between two moments of the business.
  int _between(DateTime from, DateTime to) {
    final a = tz.TZDateTime.from(from, _zone), b = tz.TZDateTime.from(to, _zone);
    return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  }

  @override
  Future<WorkspaceClock> read(String workspaceId) async => _of(workspaceId);

  @override
  Future<ClockHistory> history(String workspaceId) async =>
      ClockHistory(days: [...?_days[workspaceId]], changes: [...?_changes[workspaceId]]);

  @override
  Future<WorkspaceClock> choose(String workspaceId, DateTime local, {required int revision, bool runs = false, ClockHour? hour}) async {
    final before = _of(workspaceId);
    final chosen = tz.TZDateTime(_zone, local.year, local.month, local.day, local.hour, local.minute).toUtc();
    final ahead = _between(before.now, chosen);
    _changes.putIfAbsent(workspaceId, () => []).insert(0, (changedAt: now(), before: before.chosenAt, after: chosen));
    return _clocks[workspaceId] = _clock(
      workspaceId, revision: before.revision + 1, at: ahead > 0 ? before.now : chosen, chosen: chosen, runs: runs, left: ahead > 0 ? ahead : 0,
    );
  }

  @override
  Future<WorkspaceClock> runDay(String workspaceId) async {
    final c = _of(workspaceId), chosen = c.chosenAt;
    if (chosen == null || c.daysLeft == 0) return c;
    final wall = tz.TZDateTime.from(chosen, _zone), left = c.daysLeft - 1;
    final at = tz.TZDateTime(_zone, wall.year, wall.month, wall.day - left, wall.hour, wall.minute).toUtc();
    final day = tz.TZDateTime.from(at, _zone).toIso8601String().substring(0, 10);
    _days.putIfAbsent(workspaceId, () => []).insertAll(0, [
      for (final job in _jobs) ClockDayJob(day: day, job: job, startedAt: now(), outcome: ClockOutcome.done, made: 0),
    ]);
    return _clocks[workspaceId] = _clock(workspaceId, revision: c.revision, at: at, chosen: chosen, runs: c.runs, left: left);
  }

  @override
  Future<WorkspaceClock> reset(String workspaceId, {required int revision}) async {
    final before = _of(workspaceId);
    _changes.putIfAbsent(workspaceId, () => []).insert(0, (changedAt: now(), before: before.chosenAt, after: null));
    return _clocks[workspaceId] = _clock(workspaceId, revision: before.revision + 1, at: now());
  }
}

/// The dates of the test businesses of the Demo, which has no server a call could tell its date to.
List<Override> demoWorkspaceClockOverrides(DateTime seededAt) {
  final clocks = DemoWorkspaceClockRepository(now: () => seededAt);
  return [
    workspaceClockRepositoryProvider.overrideWith((ref) {
      ref.watch(realClockProvider);
      return clocks;
    }),
    clockHeaderProvider.overrideWithValue(null),
  ];
}
