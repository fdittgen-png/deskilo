// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T2 -- the recorded spans leave for the business's installation in batches, best effort: every five minutes and
// when the app goes out of sight, at most the installation's batch at a time, one sending after the other. What the
// server does not store it answers for (off, over budget, too large); a sending that fails is dropped, never sent again,
// and the trace says so once.
import 'dart:async';
import 'dart:math';

import '../../lifecycle/app_foreground.dart' show onLeaveForeground;
import 'timing_recorder.dart';

/// What the installation answered for a sending (1127 submit_trace_timings_v1).
typedef TimingAnswer = String;

/// Sends one batch of [rows] to the business's installation, with the device, launch, versions and platform.
typedef TimingSend = Future<TimingAnswer> Function(
  List<Map<String, Object>> rows,
);

/// How often the waiting spans leave. Each sending is a write that every open device repeats, for numbers that are read
/// days later: five minutes, and once more when the app goes out of sight.
const _timingSendEvery = Duration(minutes: 5);

/// Sends the spans a [TimingRecorder] holds, from its creation until [dispose].
class TimingSender {
  TimingSender({
    required this.recorder,
    required this.send,
    required this.batchMax,
    required this.warn,
    Duration every = _timingSendEvery,
  }) {
    _timer = Timer.periodic(every, (_) => unawaited(flush()));
    _stopListening = onLeaveForeground(() => unawaited(flush()));
  }

  final TimingRecorder recorder;
  final TimingSend send;

  /// The installation's trace.timings_batch_max.
  final int Function() batchMax;
  final void Function(String message, [Object? error, StackTrace? stack]) warn;

  late final Timer _timer;
  late final void Function() _stopListening;
  bool _sending = false;
  bool _closed = false;
  bool _warned = false;

  /// Sends what waits now, batch after batch; nothing while a sending is on its way or after [dispose]. The first batch
  /// that cannot go ends it: what is left waits for the next time.
  Future<void> flush() async {
    if (_sending || _closed) return;
    _sending = true;
    // counted before the first sending: a sending is a server call and leaves a span of its own behind
    var left = recorder.waiting;
    while (left > 0 && !_closed) {
      final rows = [for (final s in recorder.take(min(left, max(1, batchMax())))) s.toJson()];
      left -= rows.length;
      if (rows.isEmpty || !await _sent(rows)) break;
    }
    _sending = false;
  }

  /// Whether [rows] went out; dropped and never sent again when they could not, so that a missing server is no loop.
  Future<bool> _sent(List<Map<String, Object>> rows) async {
    try {
      await send(rows);
      return true;
    } on Object catch (e, st) {
      if (!_warned) {
        warn('form timings could not be sent; ${rows.length} dropped', e, st);
      }
      _warned = true;
      return false;
    }
  }

  /// Ends the sending; what still waits is dropped.
  void dispose() {
    _closed = true;
    _timer.cancel();
    _stopListening();
  }
}
