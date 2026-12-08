// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T2 -- the recorded spans leave for the business's installation in batches, best effort: every half minute, at
// most the installation's batch at a time, one sending at a time. What the server does not store it answers for
// (off, over budget, too large); a sending that fails is dropped, never sent again, and the trace says so once.
import 'dart:async';

import 'timing_recorder.dart';

/// What the installation answered for a sending (1127 submit_trace_timings_v1).
typedef TimingAnswer = String;

/// Sends [rows] measured on the business [spaceId] with [meta] (device, launch, versions, platform).
typedef TimingSubmit = Future<TimingAnswer> Function(
  String spaceId,
  Map<String, Object> meta,
  List<Map<String, Object>> rows,
);

class TimingSender {
  TimingSender({
    required this.recorder,
    required this.spaceId,
    required this.meta,
    required this.submit,
    required this.batchMax,
    required this.warn,
    Duration every = const Duration(seconds: 30),
  }) {
    _timer = Timer.periodic(every, (_) => unawaited(flush()));
  }

  final TimingRecorder recorder;
  final String spaceId;

  /// The device, the launch, the versions and the platform, read when a sending goes.
  final Future<Map<String, Object>> Function() meta;
  final TimingSubmit submit;

  /// The installation's trace.timings_batch_max.
  final int Function() batchMax;
  final void Function(String message, [Object? error, StackTrace? stack]) warn;

  late final Timer _timer;
  bool _sending = false;
  bool _closed = false;
  bool _warned = false;

  /// Sends what waits, one batch; nothing while a sending is on its way or after [dispose].
  Future<void> flush() async {
    if (_sending || _closed || recorder.waiting == 0) return;
    _sending = true;
    final rows = [for (final s in recorder.take(batchMax())) s.toJson()];
    try {
      await submit(spaceId, await meta(), rows);
    } on Object catch (e, st) {
      // dropped, never resent: a sending that cannot go is not a loop
      if (!_warned) {
        warn('form timings could not be sent; ${rows.length} dropped', e, st);
      }
      _warned = true;
    } finally {
      _sending = false;
    }
  }

  void dispose() {
    _closed = true;
    _timer.cancel();
  }
}
