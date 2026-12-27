// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4413 -- one failure type for the whole app. Whatever failed -- a server
// refusal, a network that did not answer, an answer that could not be read, a
// bug -- reaches the application as one of four cases, and a command answers
// with one outcome type. Pure Dart: no SDK, no Flutter, no localisation. The
// SDK's exceptions are turned into these in the data layer alone
// (`lib/core/data/app_failure_from.dart`); the words are chosen in
// presentation, from a refusal's code.
library;

/// A failure of the app, in one of four kinds.
sealed class AppFailure implements Exception {
  const AppFailure(this.cause);

  /// What was caught, kept for the trace; never shown to a person.
  final Object? cause;
}

/// The server (or the command itself, before anything was sent) refused, and
/// said why. Definite: nothing was done, and the same request is refused again.
final class Refusal extends AppFailure {
  const Refusal({this.code, this.message, this.details, Object? cause}) : super(cause);

  /// The refusal's code (`DKL04`, `23505`, `P0001`), or null for a local
  /// refusal raised before anything was sent.
  final String? code;

  /// The server's own sentence, for the trace and for a code no table maps.
  final String? message;

  /// What the refusal carried besides its sentence (a field, a list of ids).
  final String? details;

  @override
  String toString() => 'Refusal(${code ?? 'local'}: ${message ?? ''})';
}

/// The request did not get through, or its answer was lost on the way: a
/// socket, a timeout, a gateway status, a database that stopped the request or
/// dropped the connection. Unless [nothingDone], whether the server acted is
/// unknown, so a write is never sent again under a new request id.
final class TransportFailure extends AppFailure {
  const TransportFailure(super.cause, {this.status, this.code, this.nothingDone = false, this.repeated = false});

  /// The gateway's HTTP status, when one answered (502, 504).
  final int? status;

  /// The database's own code, when it named why (`57014`, `08006`).
  final String? code;

  /// Whether it is certain that nothing of the request stays: the database
  /// undid all of it.
  final bool nothingDone;

  /// Whether the server stopped this attempt while an earlier one of the same
  /// write may stand: a write, never a read, whose outcome is not known.
  final bool repeated;

  @override
  String toString() => 'TransportFailure(${status ?? code ?? cause})';
}

/// An answer arrived but could not be read: its shape is not the one this app
/// knows (an older or newer server, a broken row).
final class Unreadable extends AppFailure {
  const Unreadable(super.cause);

  @override
  String toString() => 'Unreadable($cause)';
}

/// A defect of the app itself: anything else.
final class Defect extends AppFailure {
  const Defect(super.cause);

  @override
  String toString() => 'Defect($cause)';
}

/// What a command answered: done with its value, refused (definite), held
/// by a validation policy, or not reached (the server stopped before it was
/// done, the outcome is unknown or the app failed).
sealed class CommandOutcome<T> {
  const CommandOutcome();
}

final class CommandDone<T> extends CommandOutcome<T> {
  const CommandDone(this.value);
  final T value;
}

final class CommandRefused<T> extends CommandOutcome<T> {
  const CommandRefused(this.refusal, {this.stack});
  final Refusal refusal;

  /// Where the refusal was first caught, so a caller that throws it again
  /// points at the failing place and not at the adapter.
  final StackTrace? stack;
}

/// A validation policy holds the command: nothing is done yet, and whoever
/// the policy names decides the pending event [eventId] (#982).
final class CommandHeld<T> extends CommandOutcome<T> {
  const CommandHeld(this.eventId);
  final String eventId;
}

/// The command got no answer that settles it. Whether it was carried out is
/// unknown, except when [nothingDone].
final class CommandUnreached<T> extends CommandOutcome<T> {
  const CommandUnreached(this.failure, {this.stack});

  /// Whether the server undid everything: there is nothing to look for, and
  /// the person may send the same request again.
  bool get nothingDone => switch (failure) {
    TransportFailure(:final nothingDone) => nothingDone,
    _ => false,
  };

  /// A [TransportFailure], an [Unreadable] answer or a [Defect].
  final AppFailure failure;

  /// Where the failure was first caught (see [CommandRefused.stack]).
  final StackTrace? stack;
}

/// Whether [failure] is a fault somebody has to look at -- an answer that
/// could not be read, or a defect of the app -- as opposed to an answer the
/// person can act on (a refusal) or a connection that will come back. The
/// trace records the first kind as an error, so it may be reported; the second
/// as a warning, which never leaves the device.
bool isReportableFailure(AppFailure failure) =>
    failure is Unreadable || failure is Defect;

/// A refusal a feature typed at its own boundary, with what its screens need
/// to word it (a quote refused as stale, with the facts it misses). It
/// reaches a command's outcome as a [Refusal] whose [AppFailure.cause] is the
/// typed refusal itself.
abstract interface class TypedRefusal implements Exception {}

/// A refusal a feature's own boundary has already read, for the trace: it
/// names the code of its meaning, so that nobody has to know the feature's
/// class to tell an expected answer from a fault.
abstract interface class ReadRefusal implements Exception {
  /// The server's code for what this refusal means, or null when the feature
  /// could not read it, or read it by words that more than one answer uses.
  String? get meaningCode;

  /// The error the transport raised, kept for the trace.
  Object? get cause;
}
