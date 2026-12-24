// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The session of the shelf: which guide is followed, and what is recorded.

import 'package:deskilo_task_guide_ui/deskilo_task_guide_ui.dart';
import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:flutter/foundation.dart';

import 'shelf_catalogue.dart';

/// Serves [GuideCommands] and [ControlFollower]: does with the open guide what
/// its reader asks, and tells it what the reader does in the app.
class ShelfSession implements GuideCommands, ControlFollower {
  /// What the layer over the app listens to.
  final ValueNotifier<GuideSessionState> state = ValueNotifier(
    const GuideSessionState(),
  );

  /// The guide of the last recording; null while there is none to follow.
  final ValueNotifier<TaskGuide?> offered = ValueNotifier(null);

  /// Opens [guide] at its first step.
  void follow(TaskGuide guide) =>
      _say(GuideRun(guide, registry: shelfRegistry));

  /// Tells the layer that a reader would see something else now.
  void _say(GuideRun? run) => state.value = GuideSessionState(
    run: run,
    revision: state.value.revision + 1,
  );

  /// What a reader sees of [run].
  static Object _seen(GuideRun run) => (
    run.state,
    run.current?.id,
    run.uncertain,
    [for (final step in run.guide.steps) run.statusOf(step.id).name].join(' '),
  );

  /// Does [change] to the open guide, if there is one. The layer is built
  /// anew for every state, so it hears only of a change that shows.
  T? _change<T>(T Function(GuideRun run) change) {
    final run = state.value.run;
    if (run == null) return null;
    final before = _seen(run);
    final answer = change(run);
    if (_seen(run) != before) _say(run);
    return answer;
  }

  @override
  void visit(String id) => _change((run) => run.visit(id));
  @override
  void acknowledge() => _change((run) => run.acknowledge());
  @override
  void skip() => _change((run) => run.skip());
  @override
  void back() => _change((run) => run.back());
  @override
  void stop() => _change((run) => run.stop());
  @override
  bool resume() {
    _change((run) => run.resume());
    return state.value.run?.state == GuideRunState.running;
  }

  @override
  void close() => _say(null);

  @override
  void opened(GuideStep step, {required String page}) {
    // A page that was open already is not opened again, so nobody else says it.
    final waits = state.value.run?.statusOf(step.id) == GuideStepStatus.pending;
    if (waits && step.action == shelfActions.openScreen) {
      this.step(shelfActions.openScreen, target: page);
    }
  }

  @override
  void step(String action, {String? target}) =>
      _change((run) => run.onAction(action, target: target));

  @override
  void Function(String outcome)? attempt(String action, {String? target}) {
    final token = _change((run) => run.onAction(action, target: target));
    if (token == null) return null;
    return (outcome) => _change((run) => run.onOutcome(outcome, token: token));
  }
}

/// Serves [RecordingSink]: keeps the recordings in memory until the app ends.
/// An app that wants them back tomorrow writes them to a file here.
class MemoryRecordings implements RecordingSink {
  /// The recordings, the oldest first.
  final List<MemoryRecording> kept = [];

  @override
  Future<RecordingWriter> begin(RecordingHeader header) async {
    final recording = MemoryRecording(onDiscard: kept.remove);
    kept.add(recording);
    return recording;
  }
}

/// Serves [RecordingWriter]: one recording, step by step as it is made.
class MemoryRecording implements RecordingWriter {
  /// An empty recording; [onDiscard] forgets it.
  MemoryRecording({required this.onDiscard});

  /// Told when the person throws the recording away.
  final void Function(MemoryRecording recording) onDiscard;

  /// The steps written so far.
  final List<RecordedStep> steps = [];

  /// The stretches between two pauses, by their number.
  final Map<int, RecordingSegment> segments = {};

  /// How the recording ended; null while it is live.
  RecordingEndReason? endReason;

  @override
  Future<void> segment(RecordingSegment segment) async =>
      segments[segment.index] = segment;
  @override
  Future<void> step(RecordedStep step) async => steps.add(step);
  @override
  Future<void> end(RecordingEndReason reason, Completeness completeness) async =>
      endReason = reason;
  @override
  Future<void> discard() async => onDiscard(this);
}
