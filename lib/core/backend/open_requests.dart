// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One id for what a person asked for, until its outcome is known: pressed again after an answer that did not come, in
// the same form or in one opened anew, the same request goes out, and the server answers what the first one did.
import '../data/app_failure_from.dart';
import '../failure/app_failure.dart';
import '../failure/request_unanswered.dart';
import '../ids/request_id.dart';
import 'sent_requests.dart';
import 'write_may_be_saved.dart';

/// The requests of one account whose answer did not come, by what each asks for.
class OpenRequests {
  final _ids = <String, String>{};

  /// Runs [write] under the id of what [asks] says: the one it was sent under before while that is unanswered, else a
  /// new one. [asks] holds everything the request says, so another content is another request. Throws what [write] threw
  /// once nothing was done, and [RequestUnanswered] while that is not known.
  Future<T> send<T>(Object asks, Future<T> Function(String requestId) write) async {
    final key = '$asks';
    final id = _ids.putIfAbsent(key, newRequestId);
    try {
      final done = await sentRequests.send(id, () => write(id));
      _ids.remove(key);
      return done;
    } on Object catch (e, st) {
      if (!writeMayBeSaved(e)) {
        _ids.remove(key);
        rethrow;
      }
      Error.throwWithStackTrace(RequestUnanswered(e), st);
    }
  }
}

/// The first save of a new document [D], which makes it and answers [S]. Its answer can be lost while the person goes on
/// editing: the next save then asks for the lost answer first and writes the edits on the document it names, so that one
/// document is made and no edit waits.
class FirstSave<D, S> {
  FirstSave(this._contentOf);

  /// What a document says, as one comparable text.
  final String Function(D document) _contentOf;

  /// The save whose answer did not come, and the id it was sent under.
  ({D document, String requestId})? _unanswered;

  /// Saves [document]: [make] makes it under a request id, [change] writes it on the one that was made.
  Future<S> save(
    D document, {
    required Future<S> Function(D document, String requestId) make,
    required Future<S> Function(D document, S made) change,
  }) async {
    final before = _unanswered;
    if (before == null) return _make((document: document, requestId: newRequestId()), make);
    if (_contentOf(before.document) == _contentOf(document)) return _make(before, make);
    final S made;
    try {
      made = await _make(before, make);
    } on Object catch (e, st) {
      if (appFailureFrom(e) is! Refusal) Error.throwWithStackTrace(e, st);
      // refused now, so it was never made: what is entered since is a document of its own
      return _make((document: document, requestId: newRequestId()), make);
    }
    _unanswered = before; // until the edits are written too
    final changed = await change(document, made);
    _unanswered = null;
    return changed;
  }

  Future<S> _make(
    ({D document, String requestId}) asked,
    Future<S> Function(D document, String requestId) make,
  ) async {
    try {
      final made = await sentRequests.send(asked.requestId, () => make(asked.document, asked.requestId));
      _unanswered = null;
      return made;
    } on Object catch (e, st) {
      _unanswered = writeMayBeSaved(e) ? asked : null;
      Error.throwWithStackTrace(e, st);
    }
  }
}
