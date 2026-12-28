// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a request sent again under its id says, once an earlier answer to it did not come.
import '../codes/dk_code.dart';
import '../data/app_failure_from.dart';
import '../failure/app_failure.dart';

/// The requests of the app's forms that keep one request id over several attempts: the ids are unique, so one record
/// serves them all.
final sentRequests = SentRequests();

/// Runs [write], which follows one of the same action that is done: when the server stops it, nothing of it is saved,
/// but the action as a whole is not undone.
Future<T> afterFirstWrite<T>(Future<T> Function() write) async {
  try {
    return await write();
  } on Object catch (e, st) {
    Error.throwWithStackTrace(afterUnknown(e, earlier: true), st);
  }
}

/// The requests of one screen or one attempt whose answer did not come, by their request id: it keeps a later attempt
/// that the server stopped from proving more than that this attempt did nothing. A look that found the outcome needs no
/// word here: the screen then lets the id go.
class SentRequests {
  final _open = <String>{};

  /// What [outcome] says of the request [requestId]: itself, or, when an earlier answer did not come and the server
  /// stopped this attempt, that the outcome is unknown. A definite answer settles the request.
  CommandOutcome<T> read<T>(String requestId, CommandOutcome<T> outcome) {
    switch (outcome) {
      case CommandUnreached(:final failure, :final stack):
        final said = answer(requestId, failure);
        return identical(said, failure) ? outcome : CommandUnreached(appFailureFrom(said), stack: stack);
      case CommandRefused(:final refusal):
        answer(requestId, refusal);
      case CommandDone() || CommandHeld():
        _open.remove(requestId);
    }
    return outcome;
  }

  /// [read] for a request that failed with [error], as a form that catches it words it.
  Object answer(String requestId, Object error) {
    final said = afterUnknown(error, earlier: _open.contains(requestId));
    switch (appFailureFrom(said)) {
      case Refusal(code: DkCode.dkg30 || DkCode.dkg31 || DkCode.dkc15):
        _open.add(requestId); // the id holds another request, which arrived and may have acted
      case Refusal(cause: StateError()):
        break; // raised by the app before anything was sent
      case Refusal():
        _open.remove(requestId);
      case TransportFailure(nothingDone: true):
        break; // the only attempt so far, and it is undone
      case TransportFailure() || Unreadable() || Defect():
        _open.add(requestId);
    }
    return said;
  }

  /// Runs [write], sent under [requestId], and throws what it threw as [answer] says it.
  Future<T> send<T>(String requestId, Future<T> Function() write) async {
    try {
      final done = await write();
      _open.remove(requestId);
      return done;
    } on Object catch (e, st) {
      Error.throwWithStackTrace(answer(requestId, e), st);
    }
  }
}
