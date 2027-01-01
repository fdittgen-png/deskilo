// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3099 (PERF-2) — the timeout sweep (`sweep_pending_events`) ran before
// every events read, on every client, on every reload. It now runs at most
// once per workspace per `messaging.inbox_sweep_interval_seconds`; reads in
// between see the feed as of the last sweep. #1909's coalescing stays:
// concurrent reads share the sweep in flight. Whoever still waits to be let
// into a business sweeps nothing there: the server refuses it (#5759).
import '../time/clock.dart';

class SweepThrottle {
  SweepThrottle({required this.clock, required this.interval, this.waits = _nobodyWaits});

  final Clock clock;
  final Duration Function() interval;

  /// Whether the person waits to be let into this workspace, as far as the app knows.
  final bool Function(String workspaceId) waits;

  static bool _nobodyWaits(String workspaceId) => false;

  final _inFlight = <String, Future<void>>{};
  final _lastDone = <String, DateTime>{};

  /// Runs [sweep] for [workspaceId] unless one finished less than
  /// [interval] ago, or the person [waits] to be let in. A failed sweep records nothing, so the next read
  /// retries it.
  Future<void> run(String workspaceId, Future<void> Function() sweep) {
    if (waits(workspaceId)) return Future.value();
    final running = _inFlight[workspaceId];
    if (running != null) return running;
    final last = _lastDone[workspaceId];
    if (last != null && clock.now().difference(last) < interval()) {
      return Future.value();
    }
    final started = () async {
      try {
        await sweep();
        _lastDone[workspaceId] = clock.now();
      } finally {
        _inFlight.remove(workspaceId)?.ignore(); // that is this future: done
      }
    }();
    _inFlight[workspaceId] = started;
    return started;
  }
}
