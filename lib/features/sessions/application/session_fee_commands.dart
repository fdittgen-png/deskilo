// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Setting a fee and making a statement, with recovery after a lost answer: one request id per intent (this rule, this line on
// this statement, this statement confirmed), kept until the server has answered. Sent again, the server answers what it did
// the first time instead of doing it twice.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../../core/backend/connection_outcome.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_fee_port.dart';
import '../domain/session_fee_rules.dart';
import '../domain/session_fee_statements.dart';

/// How a command about fees ended, with the answer [T] when the server gave one.
sealed class FeeOutcome<T> {
  const FeeOutcome();
}

/// The server answered [answer].
final class FeeDone<T> extends FeeOutcome<T> {
  const FeeDone(this.answer);

  final T answer;
}

/// The statement changed since it was read: nothing was done, and it is read again before anybody decides.
final class FeeMoved<T> extends FeeOutcome<T> {
  const FeeMoved();
}

/// The server refused, for the reason [error] names; nothing was done.
final class FeeRefused<T> extends FeeOutcome<T> {
  const FeeRefused(this.error);

  final Object error;
}

/// The answer never came: the same command can be sent again safely.
final class FeeLost<T> extends FeeOutcome<T> {
  const FeeLost(this.error);

  final Object error;
}

/// A request still waiting for its answer: its id, and the revision of the statement it named.
typedef _Sent = ({String id, int revision});

/// Sends what a person does with fees through [_port].
class SessionFeeCommands {
  SessionFeeCommands(this._port, {this._newId = newRequestId, bool Function(Object)? isLost})
    : _isLost = isLost ?? leftOutcomeUnknown;

  final SessionFeePort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// Each intent whose answer was lost, or is on its way.
  final Map<String, _Sent> _pending = {};

  /// Saves the rule [draft].
  Future<FeeOutcome<SessionFeeRule>> saveRule(String workspaceId, SessionFeeRuleDraft draft) => _run(
    'rule:$workspaceId:${jsonEncode(draft.toJson())}',
    0,
    (sent) => _port.saveRule(workspaceId, draft, requestId: sent.id),
  );

  /// Takes back the rule [ruleId], which paid nothing yet.
  Future<FeeOutcome<void>> removeRule(String workspaceId, String ruleId) =>
      _run('remove:$workspaceId:$ruleId', 0, (sent) => _port.removeRule(workspaceId, ruleId, requestId: sent.id));

  /// Proposes the statement of [supplierId] for the month that starts on [month], or brings it up to date.
  Future<FeeOutcome<FeeAnswer>> propose(String workspaceId, {required String supplierId, required DateTime month}) =>
      _run(
        'propose:$workspaceId:$supplierId:${isoDay(month)}',
        0,
        (sent) => _port.propose(workspaceId, supplierId: supplierId, day: month, requestId: sent.id),
      );

  /// Writes [change] on [statement], or takes a line back.
  Future<FeeOutcome<FeeAnswer>> changeLine(String workspaceId, SessionFeeStatement statement, FeeLineChange change) =>
      _run(
        'line:$workspaceId:${statement.id}:${jsonEncode(change.toJson())}',
        statement.revision,
        (sent) => _port.changeLine(
          workspaceId,
          statementId: statement.id,
          revision: sent.revision,
          change: change,
          requestId: sent.id,
        ),
      );

  /// Confirms [statement] as it was read, or makes the bill of a confirmed one again ([replaceRejected]).
  Future<FeeOutcome<FeeAnswer>> confirm(
    String workspaceId,
    SessionFeeStatement statement, {
    bool leaveOpen = false,
    int? acceptDifferenceMinor,
    bool replaceRejected = false,
  }) => _run(
    'confirm:$workspaceId:${statement.id}:$leaveOpen:$acceptDifferenceMinor:$replaceRejected',
    statement.revision,
    (sent) => _port.confirm(
      workspaceId,
      statementId: statement.id,
      revision: sent.revision,
      requestId: sent.id,
      how: FeeConfirmation(
        leaveOpen: leaveOpen,
        acceptDifferenceMinor: acceptDifferenceMinor,
        replaceRejected: replaceRejected,
      ),
    ),
  );

  /// Makes the bill [purchaseId] the document of [statement].
  Future<FeeOutcome<FeeAnswer>> linkInvoice(
    String workspaceId,
    SessionFeeStatement statement,
    String purchaseId, {
    int? acceptDifferenceMinor,
  }) => _run(
    'link:$workspaceId:${statement.id}:$purchaseId:$acceptDifferenceMinor',
    0,
    (sent) => _port.linkInvoice(
      workspaceId,
      statementId: statement.id,
      purchaseId: purchaseId,
      requestId: sent.id,
      acceptDifferenceMinor: acceptDifferenceMinor,
    ),
  );

  /// Runs [send] under the request of [intent], which ends with an answer or a refusal and stays after a lost one.
  Future<FeeOutcome<T>> _run<T>(String intent, int revision, Future<T> Function(_Sent sent) send) async {
    final again = _pending.containsKey(intent);
    // the revision stays the one first sent: a command that was done moved the statement on, and only the same request
    // is answered as done instead of being done again
    final sent = _pending[intent] ??= (id: _newId(), revision: revision);
    try {
      final answer = await send(sent);
      _pending.remove(intent);
      return FeeDone(answer);
    } on Object catch (e, st) {
      final lost = _isLost(e) || staysUnknown(e, earlier: again);
      TraceLogger.instance.warn(
        'sessions',
        lost ? 'a fee command lost its answer' : 'a fee command was refused',
        error: e,
        stackTrace: st,
      );
      if (lost) return FeeLost(e);
      _pending.remove(intent);
      return serverErrorCode(e) == DkCode.dk409 ? FeeMoved<T>() : FeeRefused(e);
    }
  }
}
