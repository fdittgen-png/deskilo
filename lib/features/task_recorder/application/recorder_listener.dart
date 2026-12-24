// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/observe/task_observer.dart';
import 'recorder_controller.dart';

/// Writes what the features report into the live recording. What a person
/// does with a single control is not among it: the capture notes that itself,
/// with the page and the words it finds there.
class RecorderListener with TaskListener {
  /// Hears for the recorder [_controller] answers with; null while the
  /// recorder was never opened, which this never does by itself.
  RecorderListener(this._controller);

  final RecorderController? Function() _controller;

  @override
  void step(TaskStep step) => _controller()?.record(
    step.action,
    target: step.target,
    payload: step.payload,
    values: step.values,
  );

  @override
  Object? attempt(TaskStep step) => _controller()?.attempt(
    step.action,
    target: step.target,
    payload: step.payload,
    values: step.values,
  );

  /// A late answer from an older recording is dropped by the controller.
  @override
  void result(
    Object token,
    String outcome, {
    Map<String, Object?> payload = const {},
  }) {
    if (token is! OperationToken) return;
    _controller()?.outcome(token, outcome, payload: payload);
  }
}
