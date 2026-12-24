// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a command's answer or error says of it, as categories: a refusal
// becomes "a conflict" or "a policy", never the server's words.
import 'dart:async';

import 'package:meta/meta.dart';

import '../codes/pg_code.dart';
import '../trace/trace_logger.dart' show isTransientNetworkFailure;
import '../validation/pending_validation.dart';
import 'task_ids.dart';
import 'task_observer.dart';

/// How a command ended, ready for [TaskAttempt.resolveWith].
typedef Observation = ({String outcome, Map<String, Object?> payload});

/// What a thrown error says of a command, under the command's own outcome ids.
/// A lost connection or a timeout is an outcome nobody can vouch for: what was
/// asked for may or may not have happened. Any other error is a refusal.
Observation errorObservation(
  Object error, {
  required String refused,
  required String unknown,
}) {
  if (error is TimeoutException || isTransientNetworkFailure(error)) {
    return (outcome: unknown, payload: const <String, Object?>{});
  }
  return (outcome: refused, payload: {'refusal': refusalCategory(error)});
}

/// The refusal category of a server error.
@visibleForTesting
String refusalCategory(Object error) {
  final text = error.toString().toLowerCase();
  bool any(List<String> marks) => marks.any(text.contains);
  if (any([
    '23p01',
    'overlap',
    'conflict',
    'already booked',
    'already reserved',
    'taken',
  ])) {
    return 'conflict';
  }
  if (any(['quota', 'allowance', 'simultaneous', 'limit'])) return 'quota';
  if (any(['closed', 'opening hours', 'outside the opening'])) {
    return 'closed';
  }
  if (any([
    PgCode.insufficientPrivilege,
    'permission',
    'not allowed',
    'not an admin',
    'forbidden',
  ])) {
    return 'permission';
  }
  if (any(['policy', 'horizon', 'past', 'duration', 'granularity'])) {
    return 'policy';
  }
  return 'other';
}

/// Runs the save of a setting, [command], for [attempt] and reports its real
/// result. The value or the error goes back to the caller unchanged, so a
/// guarded caller behaves as before; without an attempt it simply runs.
Future<T> observeSetting<T>(
  TaskAttempt? attempt,
  Future<T> Function() command,
) async {
  if (attempt == null) return command();
  try {
    final value = await command();
    attempt.resolve(SettingOutcomes.saved);
    return value;
  } on PendingValidationException {
    attempt.resolve(SettingOutcomes.pending);
    rethrow;
  } catch (e, st) {
    attempt.resolveWith(
      errorObservation(
        e,
        refused: SettingOutcomes.notSaved,
        unknown: SettingOutcomes.unknown,
      ),
    );
    // The caller traces it, exactly as before.
    Error.throwWithStackTrace(e, st);
  }
}
