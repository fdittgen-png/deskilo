// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/failure/app_failure.dart';

/// Why the server refuses a whole call about a file.
enum TakeOnRefusal {
  /// It brings none of the kinds the server knows.
  kindUnknown('kind', 'unknown'),

  /// The lines are not what the server takes as lines.
  rowsMalformed('rows', 'malformed'),

  /// The file has no line.
  rowsEmpty('rows', 'empty'),

  /// The file has more lines than are taken at once.
  rowsTooMany('rows', 'too_many'),

  /// The file has columns the kind does not have.
  rowsUnknownColumns('rows', 'unknown_columns'),

  /// The file is known, but these are not the lines it had.
  rowsOtherFile('rows', 'other_file'),

  /// The fingerprint is none.
  fingerprintMalformed('sha256', 'malformed'),

  /// The file has no name, or one that is too long.
  fileNameMalformed('file_name', 'malformed'),

  /// The business has no such file.
  batchUnknown('batch', 'unknown'),

  /// The file was taken back.
  batchUndone('batch', 'undone'),

  /// The values are not kept any more: the file is brought again.
  batchValuesGone('batch', 'values_gone'),

  /// Some lines are not checked yet.
  batchUnchecked('batch', 'unchecked'),

  /// Nothing of the file was written, so nothing can be taken back.
  batchNothingWritten('batch', 'nothing_written');

  const TakeOnRefusal(this.field, this.reason);

  /// What the refusal is about, as the server names it.
  final String field;

  /// What is wrong with it, as the server names it.
  final String reason;

  /// The refusal the server names by [field] and [reason], or null for one this build does not know.
  static TakeOnRefusal? of(String? field, String? reason) =>
      values.where((r) => r.field == field && r.reason == reason).firstOrNull;
}

/// Why bringing a file stopped. The case and its details, never a text for a person.
sealed class TakeOnFailure implements TypedRefusal {
  const TakeOnFailure();
}

/// The server refused the call.
class TakeOnRefused extends TakeOnFailure {
  /// The refusal [why], with what the server named beside it.
  const TakeOnRefused(this.why, {this.columns = const [], this.line, this.rows, this.max});

  /// The refusal.
  final TakeOnRefusal why;

  /// The columns that are not known.
  final List<String> columns;

  /// The line that is wrong.
  final int? line;

  /// How many lines the file has, when they are too many.
  final int? rows;

  /// How many lines are taken at once.
  final int? max;

  @override
  String toString() => 'TakeOnRefused(${why.name})';
}

/// The person may not bring a file of this kind here.
class TakeOnNotAllowed extends TakeOnFailure {
  /// The refusal.
  const TakeOnNotAllowed();
}

/// The server was not reached, or its answer was lost. What it did stands: the same step goes on from there.
class TakeOnNotReached extends TakeOnFailure {
  /// The lost call and its [cause].
  const TakeOnNotReached(this.cause);

  /// What was caught, for the trace.
  final TransportFailure cause;
}

/// The server answered twice in a row that the same number of lines is open: the run stops instead of asking for ever.
class TakeOnNeverDone extends TakeOnFailure {
  /// The stop, with the lines still [open].
  const TakeOnNeverDone(this.open);

  /// The lines still open.
  final int open;
}

/// Anything else: a refusal every page knows, an answer that cannot be read, a defect.
class TakeOnFailed extends TakeOnFailure {
  /// The app's own [failure].
  const TakeOnFailed(this.failure);

  /// What it was.
  final AppFailure failure;

  @override
  String toString() => 'TakeOnFailed($failure)';
}
