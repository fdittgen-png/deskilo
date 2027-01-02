// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One request id per intent, kept until the server has answered: a resend after a lost answer gets the first answer and is
// never done twice. An answer or a refusal ends the intent, so the same content sent later is a new one.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';

/// Runs writes of the sessions under the request id of their intent.
class IntentRequests {
  /// [what] names the writes in the log.
  IntentRequests(this.what, {this._newId = newRequestId, bool Function(Object)? isLost})
    : _isLost = isLost ?? leftOutcomeUnknown;

  final String what;
  final String Function() _newId;
  final bool Function(Object) _isLost;
  final Map<String, String> _pending = {};

  /// Runs [act] under the request id of [intent]. Answers null when it was done, else the server's refusal or the lost
  /// answer's error, for the page to word.
  Future<Object?> run(String intent, Future<void> Function(String id) act) async {
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      await act(id);
      _pending.remove(intent);
      return null;
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        TraceLogger.instance.warn('sessions', '$what lost its answer', error: e, stackTrace: st);
        return afterUnknown(e, earlier: again);
      }
      TraceLogger.instance.warn('sessions', '$what was refused', error: e, stackTrace: st);
      _pending.remove(intent);
      return e;
    }
  }
}
