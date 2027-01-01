// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4413 -- the one conversion from what was caught to an [AppFailure], at the
// data boundary. It reads the SDK through `server_error.dart` (the one file
// that knows what a server error is made of) and never lets an SDK type pass
// above `data/`.
library;

import 'dart:async' show TimeoutException;
import 'dart:io' show SocketException;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;

import '../cache/read_failure.dart';
import '../codes/pg_code.dart';
import '../failure/app_failure.dart';
import '../failure/request_unanswered.dart';
import '../trace/trace_logger.dart';
import '../validation/pending_validation.dart';
import 'server_error.dart';

final _httpStatus = RegExp(r'^\d{3}$');

/// [error] as an [AppFailure]. A failure already converted passes through.
///
/// - A three-digit code is the gateway's HTTP status: a transport failure (a
///   502 or 504 says nothing about the commit).
/// - A code that says the server stopped and undid everything
///   ([PgCode.undidEverything]), or that the connection to its database broke
///   ([PgCode.connectionBroke]): a transport failure too, the first with
///   [TransportFailure.nothingDone].
/// - An answer the server sent with its own message is a [Refusal].
/// - A [StateError] is a local refusal raised before anything was sent.
/// - A lost socket, a timeout, an authentication fetch that did not answer:
///   [TransportFailure].
/// - An answer whose shape could not be read: [Unreadable]. That includes the
///   reader's own [JsonShapeException] and a cached read that did not parse
///   ([CachedReadInvalid]): neither is a defect of the app, and neither is an
///   empty answer.
/// - Anything else: [Defect].
AppFailure appFailureFrom(Object error) {
  if (error is AppFailure) return error;
  if (error is RequestUnanswered) return appFailureFrom(error.cause);
  if (error is TypedRefusal) return Refusal(cause: error);
  if (error is JsonShapeException || error is CachedReadInvalid) {
    return Unreadable(error);
  }
  final code = serverErrorCode(error);
  if (code != null && _httpStatus.hasMatch(code)) {
    return TransportFailure(error, status: int.parse(code));
  }
  final nothingDone = PgCode.undidEverything.contains(code);
  if (nothingDone || PgCode.connectionBroke(code)) {
    return TransportFailure(error, code: code, nothingDone: nothingDone);
  }
  final message = serverErrorMessage(error);
  if (message != null && !isAuthTransportError(error)) {
    return Refusal(code: code, message: message, details: serverErrorDetails(error), cause: error);
  }
  return switch (error) {
    StateError(:final message) => Refusal(message: message, cause: error),
    SocketException() || TimeoutException() => TransportFailure(error),
    _ when isAuthTransportError(error) => TransportFailure(error),
    FormatException() || TypeError() => Unreadable(error),
    _ => Defect(error),
  };
}

/// What a failed LOOK for an earlier write answers: not reached, and never
/// [CommandUnreached.nothingDone]. The server that stopped the look undid the
/// look; the write it was looking for may stand.
CommandUnreached<T> lookUnreached<T>(Object error) =>
    CommandUnreached(appFailureFrom(afterUnknown(error, earlier: true)));

/// Whether [error], the answer to a request sent again, leaves open what the request did. It does when an earlier answer
/// to the same request did not come ([earlier]) and the server now stopped and undid everything: only this attempt is
/// undone, the first may stand.
bool staysUnknown(Object error, {required bool earlier}) =>
    earlier &&
    switch (appFailureFrom(error)) {
      TransportFailure(:final nothingDone) => nothingDone,
      _ => false,
    };

/// What [error] says of a request sent under one id: [error] itself, or, when it [staysUnknown], the unknown answer it
/// amounts to, never [TransportFailure.nothingDone].
Object afterUnknown(Object error, {required bool earlier}) => switch (appFailureFrom(error)) {
  TransportFailure(:final cause, :final code) when staysUnknown(error, earlier: earlier) =>
    TransportFailure(cause, code: code, repeated: true),
  _ => error,
};

/// Runs [action] and answers with its outcome: done, refused (definite), or
/// not reached. An error of the app is answered as [CommandUnreached] with a
/// [Defect], never rethrown: the screen says so and the trace keeps it.
/// [what] names the command in the trace.
Future<CommandOutcome<T>> runCommand<T>(
  Future<T> Function() action, {
  String what = 'a command did not complete',
}) async {
  try {
    return CommandDone(await action());
  } on PendingValidationException catch (e, st) {
    TraceLogger.instance.log(TraceLevel.info, 'command', '$what: held for validation', error: e, stackTrace: st);
    return CommandHeld(e.eventId);
  } on Object catch (e, st) {
    final failure = appFailureFrom(e);
    // A refusal or a lost connection is an answer: a warning. An unreadable
    // answer or a defect is a fault: an error, which the reporter may send.
    TraceLogger.instance.log(
      isReportableFailure(failure) ? TraceLevel.error : TraceLevel.warn,
      'command',
      '$what: $failure',
      error: e,
      stackTrace: st,
    );
    return switch (failure) {
      final Refusal r => CommandRefused(r, stack: st),
      final other => CommandUnreached(other, stack: st),
    };
  }
}
