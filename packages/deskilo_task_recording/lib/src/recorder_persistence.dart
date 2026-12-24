// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Ordered, failure-isolated writes and finalization of a recording; how a step
// is placed (its page, the limits) and what the controller tells its listeners.
part of '../recorder_controller.dart';

/// The part of the controller that places steps and hands them to the store.
extension _RecorderPersistence on RecorderController {
  /// Puts one write behind those before it; a queue that is full, or a write
  /// that fails, ends the recording.
  void _enqueue(Future<void> Function(RecordingWriter) write) {
    final writer = _writer;
    if (writer == null || _writeFailed) return;
    if (_queued >= limits.maxQueuedWrites) {
      _writeFailed = true;
      log.warn('write queue full; recording stopped');
      _end(RecordingEndReason.storageFailed);
      return;
    }
    _queued++;
    _chain = _chain.then((_) async {
      // After one failed write, nothing more goes to that recording: a
      // later line after a missing one would read as a sound file.
      if (identical(writer, _failedWriter)) {
        if (identical(writer, _writer)) _queued--;
        return;
      }
      try {
        await write(writer);
      } on Object catch (e, st) {
        log.warn(
          'write failed (${e.runtimeType}); recording stopped',
          stackTrace: st,
        );
        _failedWriter = writer;
        if (identical(writer, _writer)) {
          _writeFailed = true;
          if (_live) {
            _end(RecordingEndReason.storageFailed);
          } else if (_state == RecorderState.ended) {
            // Stopped, but the end never reached the disk: partial.
            _endReason = RecordingEndReason.storageFailed;
            _emit();
          }
        }
      }
      if (identical(writer, _writer)) _queued--;
    });
  }

  /// Ends the live recording for [reason] and writes its end.
  void _end(RecordingEndReason reason) {
    if (!_live) return;
    final last = _segments.removeLast();
    _segments.add(last.endMs == null ? last.closedAt(_elapsed()) : last);
    final closed = _segments.last;
    _endReason = reason;
    _state = RecorderState.ended;
    if (!_writeFailed) {
      _enqueue((w) => w.segment(closed));
      final completeness = completenessOf(reason, _steps);
      _enqueue((w) => w.end(reason, completeness));
    }
    _emit();
  }

  /// Waits until every write that was queued is done.
  Future<void> _drain() async {
    try {
      await _chain;
    } on Object catch (e, st) {
      log.warn(
        'drain failed (${e.runtimeType})',
        stackTrace: st,
      );
    }
  }

  /// Runs [body]; a fault in it ends the recording and reaches nobody.
  void _guard(void Function() body) {
    try {
      body();
    } on Object catch (e, st) {
      // The recorder failing is never the task failing.
      log.warn(
        'observation failed (${e.runtimeType}); recording stopped',
        stackTrace: st,
      );
      _writeFailed = true;
      try {
        _end(RecordingEndReason.storageFailed);
      } on Object catch (e, st) {
        log.warn(
          'could not end the recording (${e.runtimeType})',
          stackTrace: st,
        );
        _state = RecorderState.ended;
      }
    }
  }

  /// The page a step stands on: the one it names, the one it opened, the one
  /// the person is on, else the one its surface belongs to.
  String? _referencePage({
    String? action,
    String? surface,
    String? target,
    String? page,
  }) {
    if (page != null) return pages.pageOf(page);
    if (registry.action(action)?.generic == GenericAction.openScreen) {
      return pages.pageOf(target);
    }
    return _page ?? pages.pageOfSurface(surface);
  }

  /// [raw] as the vocabulary of the host lets a step keep it: only the fields
  /// [declared] names, only their known values.
  SafePayload _minimized(Set<String> declared, Map<String, Object?> raw) =>
      SafePayload.minimize(declared, raw, fields: registry.safeFields);

  /// Milliseconds since the start of the recording.
  int _elapsed() => max(0, _clock() - _startMs);

  /// Adds [step] when it has a page and the limits allow it; false when it
  /// ended the recording instead.
  bool _append(RecordedStep step) {
    final attemptPage = step.kind == StepKind.observation
        ? _steps.where((s) => s.isAttempt && s.op == step.op).firstOrNull?.page
        : null;
    final page =
        attemptPage ??
        _referencePage(
          action: step.action,
          surface: step.surface,
          target: step.target,
          page: step.page,
        );
    if (page == null) {
      _end(RecordingEndReason.referenceMissing);
      return false;
    }
    _page ??= page;
    step = step.renumbered(step.seq, page: page);
    if (_steps.length >= limits.maxSteps ||
        step.elapsedMs > limits.maxDuration.inMilliseconds) {
      _end(RecordingEndReason.limitReached);
      return false;
    }
    final size = utf8.encode(jsonEncode(encodeStep(step))).length + 1;
    if (_bytes + size > limits.maxBytes) {
      _end(RecordingEndReason.limitReached);
      return false;
    }
    _bytes += size;
    _steps.add(step);
    _enqueue((w) => w.step(step));
    _emit();
    return true;
  }

  /// Tells the listeners the status now.
  void _emit() {
    if (!_changes.isClosed) _changes.add(status);
  }

  /// The prerequisites of [given] that the host knows, with a value it knows.
  List<Prerequisite> _validPrerequisites(List<Prerequisite> given) => [
    for (final p in given.take(limits.maxPrerequisites))
      if (registry.prerequisite(p.id) case final spec?)
        if ((spec.values.isEmpty && p.value == null) ||
            spec.values.contains(p.value))
          p,
  ];

  /// A write or discard whose failure is traced, never thrown into the task being recorded.
  Future<void> _quietlyDone(Future<void> Function() body) async {
    try {
      await body();
    } on Object catch (e, st) {
      log.warn(
        'discard failed (${e.runtimeType})',
        stackTrace: st,
      );
    }
  }
}
