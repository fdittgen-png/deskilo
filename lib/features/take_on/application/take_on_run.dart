// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_file.dart';
import '../domain/take_on_repository.dart';
import 'take_on_request_id.dart';

/// Where a file is on its way into the business.
enum TakeOnStep {
  /// It is handed over; the server has not answered yet.
  staging,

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

  /// The file was taken back. It goes on when the person brings it again.
  takenBack,
}

/// What the run tells about a file.
class TakeOnProgress {
  /// The file at [step], with what the server said last.
  const TakeOnProgress(this.step, {this.standing, this.working = false, this.failure});

  /// Where the file is.
  final TakeOnStep step;

  /// The last answer of the server, or null before the first one.
  final TakeOnStanding? standing;

  /// Whether a call is on its way.
  final bool working;

  /// Why the run stopped, or null. The step and the counts stay the last ones known: the same step goes on from there.
  final TakeOnFailure? failure;

  /// How many lines of [all] this step has behind it.
  int get done => switch ((step, standing)) {
    (_, null) || (TakeOnStep.staging, _) => 0,
    (TakeOnStep.adding || TakeOnStep.added, final now?) => now.written ?? 0,
    (_, final now?) => now.counts.rows - now.left,
  };

  /// How many lines this step is about: the accepted ones while they are added, otherwise all.
  int get all => switch ((step, standing)) {
    (_, null) => 0,
    (TakeOnStep.adding || TakeOnStep.added, final now?) => (now.written ?? 0) + now.toWrite,
    (_, final now?) => now.counts.rows,
  };

  /// The same place, no call on its way, and why it stopped when it did.
  TakeOnProgress _stopped([TakeOnFailure? failure]) => TakeOnProgress(step, standing: standing, failure: failure);
}

/// Takes one file through its steps and tells what it does.
///
/// It keeps nothing the server does not know: every step asks how much is open and goes on from there, so a step that
/// stopped is called once more, also in another run after the app was closed ([open]). Two calls never run at the same
/// time: the second waits for the first.
class TakeOnRun {
  /// A run in one business. [onChange] hears of every step and every answer.
  TakeOnRun(this._repository, this._workspaceId, {this.onChange});

  final TakeOnRepository _repository;
  final String _workspaceId;

  /// Hears of every step and every answer.
  final void Function(TakeOnProgress progress)? onChange;

  TakeOnProgress _progress = const TakeOnProgress(TakeOnStep.staging);
  TakeOnFile? _file;
  Future<void> _last = Future.value();

  /// Where the file is.
  TakeOnProgress get progress => _progress;

  /// Hands [file] over and checks every line of it. Nothing is added.
  Future<TakeOnProgress> bring(TakeOnFile file) => _alone(() async {
    _file = file;
    _tell(const TakeOnProgress(TakeOnStep.staging, working: true));
    final standing = await _repository.stage(_workspaceId, file, requestId: takeOnRequestId(file));
    // a stored answer only says where the file stands: one that was taken back comes again by a request of its own
    _hear(standing.replayed && standing.state.isTakenBack ? await _stageAgain(file) : standing);
    await _checkAll();
  });

  /// Goes on with [batch], a file brought before, up to the verdict of every line. One that was taken back stays so.
  Future<TakeOnProgress> open(TakeOnBatch batch) => _alone(() async {
    _file = null;
    _hear(TakeOnStanding.ofBatch(batch));
    if (batch.state.isTakenBack) return;
    // the list does not say how many lines are written: the check answers it, also when no line is open
    _hear(await _repository.check(_workspaceId, batch.id));
    await _checkAll();
  });

  /// Checks what is not checked yet.
  Future<TakeOnProgress> check() => _alone(_checkAll);

  /// Adds every accepted line that is not added yet. The person says so: no other step calls it.
  Future<TakeOnProgress> add() => _alone(() async {
    final standing = _progress.standing;
    if (standing == null || standing.left > 0) throw const TakeOnRefused(TakeOnRefusal.batchUnchecked);
    await _until(TakeOnStep.adding, (now) => now.toWrite, _repository.apply);
  });

  Future<void> _checkAll() => _until(TakeOnStep.checking, (now) => now.left, _repository.check);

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
      final next = await _withValues(() => call(_workspaceId, now.batchId));
      _hear(next);
      if (open(next) >= open(now)) throw TakeOnNeverDone(open(next));
    }
  }

  /// Makes [call]. When the server has emptied the values meanwhile and the file is at hand, it is handed over again
  /// first: the person has just brought it.
  Future<TakeOnStanding> _withValues(Future<TakeOnStanding> Function() call) async {
    try {
      return await call();
    } on TakeOnRefused catch (refused, stack) {
      final file = _file;
      if (refused.why != TakeOnRefusal.batchValuesGone || file == null) rethrow;
      TraceLogger.instance.warn(
        'take_on',
        'the values were emptied: the file is handed over again',
        error: refused,
        stackTrace: stack,
      );
      await _stageAgain(file);
      return call();
    }
  }

  /// Hands [file] over by a new request, so that the server takes its lines in once more.
  Future<TakeOnStanding> _stageAgain(TakeOnFile file) =>
      _repository.stage(_workspaceId, file, requestId: newRequestId());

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
  void _hear(TakeOnStanding now) => _tell(
    TakeOnProgress(
      switch (now) {
        _ when now.state.isTakenBack => TakeOnStep.takenBack,
        _ when now.left > 0 => _progress.step == TakeOnStep.checking ? TakeOnStep.checking : TakeOnStep.staged,
        _ when now.toWrite > 0 => now.state == TakeOnState.applying ? TakeOnStep.adding : TakeOnStep.checked,
        _ => now.state == TakeOnState.applied ? TakeOnStep.added : TakeOnStep.checked,
      },
      standing: now,
      working: true,
    ),
  );

  void _tell(TakeOnProgress progress) {
    _progress = progress;
    onChange?.call(progress);
  }
}
