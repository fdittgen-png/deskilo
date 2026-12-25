// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:math';

import '../../../core/trace/trace_logger.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_in_use.dart';
import '../domain/take_on_repository.dart';

/// Where a file is on its way into the business.
enum TakeOnStep {
  /// The server has it; no line is checked by this run yet.
  staged,

  /// Its lines are being checked.
  checking,

  /// Every line has its verdict. Nothing is added before the person says so.
  checked,

  /// Its accepted lines are being added.
  adding,

  /// Every accepted line is added.
  added,

  /// What it wrote is being taken back, or that stopped halfway.
  takingBack,

  /// The file was taken back. It goes on when the person brings it again.
  takenBack,
}

/// What the run tells about a file.
class TakeOnProgress {
  /// The file at [step], with what the server said last.
  const TakeOnProgress(
    this.step, {
    this.standing,
    this.working = false,
    this.failure,
    this.inUse,
    this._had = 0,
  });

  /// Where [batch] is by the list of files alone: the run has not asked the server yet.
  TakeOnProgress.first(TakeOnBatch batch)
    : this._heard(TakeOnStanding.ofBatch(batch), const TakeOnProgress(TakeOnStep.staged));

  /// The step the answer [now] stands for, the file having been at [before]; the call that brought it still runs.
  /// [inUse] is what is in the way of taking it back.
  TakeOnProgress._heard(TakeOnStanding now, TakeOnProgress before, {TakeOnInUse? inUse})
    : this(
        switch (now) {
          _ when now.state == TakeOnState.undone => TakeOnStep.takenBack,
          _ when now.state == TakeOnState.undoing => TakeOnStep.takingBack,
          // stopped by a record in use, the server calls the file half added: that some are back is told by their number
          _ when before.step == TakeOnStep.takingBack && _recordsOf(now) < before._had => TakeOnStep.takingBack,
          _ when now.left > 0 => before.step == TakeOnStep.checking ? TakeOnStep.checking : TakeOnStep.staged,
          _ when now.state == TakeOnState.applying => TakeOnStep.adding,
          _ when now.state == TakeOnState.applied && now.toWrite == 0 => TakeOnStep.added,
          _ => TakeOnStep.checked,
        },
        standing: now,
        working: true,
        inUse: inUse,
        // a run that finds the file half taken back counts the lines without a verdict as the ones that came back
        had: now.state.isTakenBack && before._had == 0 ? now.left + _recordsOf(now) : before._had,
      );

  /// Where the file is.
  final TakeOnStep step;

  /// The last answer of the server, or null before the first one.
  final TakeOnStanding? standing;

  /// Whether a call is on its way.
  final bool working;

  /// Why the run stopped, or null. The step and the counts stay the last ones known: the same step goes on from there.
  final TakeOnFailure? failure;

  /// The records that kept the file from being taken back, or null. It is no failure: the server answered, and what was
  /// taken back before stays so.
  final TakeOnInUse? inUse;

  /// How many lines had a record when the taking back began. The open lines do not tell what came back: some can have
  /// been open before.
  final int _had;

  /// How many lines of the file have a record at [now]. The list of files does not say it: there they are the accepted
  /// lines that do not wait.
  static int _recordsOf(TakeOnStanding now) =>
      now.written ?? (now.state == TakeOnState.undone ? 0 : now.counts.accepted - now.toWrite);

  /// How many lines of [all] this step has behind it.
  int get done => switch ((step, standing)) {
    (_, null) => 0,
    (TakeOnStep.adding || TakeOnStep.added, final now?) => now.written ?? 0,
    (TakeOnStep.takingBack || TakeOnStep.takenBack, final now?) => max(0, _had - _recordsOf(now)),
    (_, final now?) => now.counts.rows - now.left,
  };

  /// How many lines this step is about: the accepted ones while they are added, the ones that had a record while they are
  /// taken back, otherwise all.
  int get all => switch ((step, standing)) {
    (_, null) => 0,
    (TakeOnStep.adding || TakeOnStep.added, final now?) => (now.written ?? 0) + now.toWrite,
    (TakeOnStep.takingBack || TakeOnStep.takenBack, final now?) => max(_had, _recordsOf(now)),
    (_, final now?) => now.counts.rows,
  };

  /// The same place, no call on its way, and why it stopped when it did.
  TakeOnProgress _stopped([TakeOnFailure? failure]) =>
      TakeOnProgress(step, standing: standing, failure: failure, inUse: inUse, had: _had);
}

/// Takes one file through its steps and tells what it does.
///
/// It begins with [open]. It keeps nothing the server does not know: every step asks how much is open and goes on from
/// there, so a step that stopped is called once more, also in another run after the app was closed. Two calls never run
/// at the same time: the second waits for the first.
class TakeOnRun {
  /// A run of one file in one business. [onChange] hears of every step and every answer.
  TakeOnRun(this._repository, this._workspaceId, {this.onChange});

  final TakeOnRepository _repository;
  final String _workspaceId;

  /// Hears of every step and every answer.
  final void Function(TakeOnProgress progress)? onChange;

  TakeOnProgress _progress = const TakeOnProgress(TakeOnStep.staged);
  Future<void> _last = Future.value();

  /// Where the file is.
  TakeOnProgress get progress => _progress;

  /// Begins with [batch], as the list of files has it, and checks it up to the verdict of every line. Nothing is added,
  /// and a file that was taken back stays so.
  Future<TakeOnProgress> open(TakeOnBatch batch) => _alone(() async {
    _tell(TakeOnProgress.first(batch));
    await _checkAll();
  });

  /// Asks the server where the file stands and checks what is not checked yet.
  Future<TakeOnProgress> check() => _alone(_checkAll);

  /// Adds every accepted line that is not added yet. The person says so: no other step calls it.
  Future<TakeOnProgress> add() => _alone(() async {
    final standing = _progress.standing;
    if (standing == null || standing.left > 0) throw const TakeOnRefused(TakeOnRefusal.batchUnchecked);
    await _until(TakeOnStep.adding, (now) => now.toWrite, _repository.apply);
  });

  /// Takes back what the file wrote until nothing is left of it, or until a record is in use: then the progress names what
  /// is in the way. The person says so: no other step calls it. Called again it goes on where the server stands.
  Future<TakeOnProgress> takeBack() => _alone(() async {
    final before = _progress;
    final had = switch (before.standing) {
      final now? when before.step != TakeOnStep.takingBack => TakeOnProgress._recordsOf(now),
      _ => before._had,
    };
    for (;;) {
      final now = _progress.standing;
      if (now == null) throw const TakeOnRefused(TakeOnRefusal.batchNothingWritten);
      if (now.state == TakeOnState.undone) return;
      _tell(TakeOnProgress(TakeOnStep.takingBack, standing: now, working: true, had: had));
      final (:standing, :inUse) = await _repository.undo(_workspaceId, now.batchId);
      _tell(TakeOnProgress._heard(standing, _progress, inUse: inUse));
      if (inUse != null || standing.state == TakeOnState.undone) return;
      final (written, left) = (now.written, standing.written ?? 0);
      if (written != null && left >= written) throw TakeOnNeverDone(left);
    }
  });

  /// Checks to the last line. The server is asked once in any case: only its answer says how many lines are written.
  Future<void> _checkAll() async {
    final now = _progress.standing;
    if (now == null || now.state.isTakenBack) return;
    if (now.left > 0) return _until(TakeOnStep.checking, (now) => now.left, _repository.check);
    _tell(TakeOnProgress(_progress.step, standing: now, working: true));
    _hear(await _repository.check(_workspaceId, now.batchId));
  }

  /// Repeats [call] until nothing is [open]. A server that answers the same number twice in a row would be asked for
  /// ever: the run stops there.
  Future<void> _until(
    TakeOnStep step,
    int Function(TakeOnStanding) open,
    Future<TakeOnStanding> Function(String workspaceId, String batchId) call,
  ) async {
    for (;;) {
      final now = _progress.standing;
      if (now == null || open(now) == 0 || now.state.isTakenBack) return;
      _tell(TakeOnProgress(step, standing: now, working: true));
      final next = await call(_workspaceId, now.batchId);
      _hear(next);
      if (open(next) >= open(now)) throw TakeOnNeverDone(open(next));
    }
  }

  /// Runs [work] when every call before it has ended, and tells how it ended.
  Future<TakeOnProgress> _alone(Future<void> Function() work) async {
    final before = _last;
    final ended = Completer<void>();
    _last = ended.future;
    await before;
    try {
      await work();
      _tell(_progress._stopped());
    } on TakeOnFailure catch (failure, stack) {
      TraceLogger.instance.warn(
        'take_on',
        'the run stopped at ${_progress.step.name}',
        error: failure,
        stackTrace: stack,
      );
      _tell(_progress._stopped(failure));
    } finally {
      ended.complete();
    }
    return _progress;
  }

  /// Takes in what the server says: the counts, and the step they stand for.
  void _hear(TakeOnStanding now) => _tell(TakeOnProgress._heard(now, _progress));

  void _tell(TakeOnProgress progress) {
    _progress = progress;
    onChange?.call(progress);
  }
}
