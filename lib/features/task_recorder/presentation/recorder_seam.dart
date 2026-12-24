// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a screen reports of a task, said to the app's one observer.

import 'package:deskilo_task_recording/step_values.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/observe/task_observer.dart';
import '../../../core/validation/pending_validation.dart';
import '../application/booking_observation.dart' show errorObservation;
import '../domain/action_registry.dart';

export '../../../core/observe/task_observer.dart' show TaskAttempt;

/// A non-command step: a navigation, a selection, a committed field.
void recordTaskStep(
  WidgetRef ref,
  String actionId, {
  String? target,
  Map<String, Object?> payload = const {},
  StepValues values = StepValues.none,
}) => taskObserver.step(
  actionId,
  target: target,
  payload: payload,
  values: values,
);

/// Null when nobody listens; the command runs regardless.
TaskAttempt? recordTaskAttempt(
  WidgetRef ref,
  String actionId, {
  String? target,
  Map<String, Object?> payload = const {},
  StepValues values = StepValues.none,
}) => taskObserver.attempt(
  actionId,
  target: target,
  payload: payload,
  values: values,
);

/// #1884 B — runs [command] for [attempt] and records its real result:
/// [done] when it returns, [pending] when a policy holds it for a
/// decision, [refused] or [unknown] as [errorObservation] reads the
/// error. The value or the error goes back to the caller unchanged, so
/// a guarded caller (runGuarded's snack, its bool) behaves as before;
/// with no recording, [command] simply runs.
Future<T> _observeTaskCommand<T>(
  TaskAttempt? attempt,
  Future<T> Function() command, {
  required String done,
  required String pending,
  required String refused,
  required String unknown,
}) async {
  if (attempt == null) return command();
  try {
    final value = await command();
    attempt.resolve(done);
    return value;
  } on PendingValidationException {
    attempt.resolve(pending);
    rethrow;
  } catch (e, st) {
    attempt.resolveWith(
      errorObservation(e, refused: refused, unknown: unknown),
    );
    // The caller traces it, exactly as before.
    Error.throwWithStackTrace(e, st);
  }
}

/// A management form's save, observed with the setting outcomes.
Future<T> observeTaskSetting<T>(
  TaskAttempt? attempt,
  Future<T> Function() command,
) => _observeTaskCommand(
  attempt,
  command,
  done: RecorderOutcomes.settingSaved,
  pending: RecorderOutcomes.settingPending,
  refused: RecorderOutcomes.settingNotSaved,
  unknown: RecorderOutcomes.settingUnknown,
);
