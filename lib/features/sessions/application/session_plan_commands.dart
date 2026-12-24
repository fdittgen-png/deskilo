// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- what the planner does to a business's draft. One command plans a change: the drag of a session,
// the form of a class and the keys all call [SessionPlanCommands.plan], which adds the change to the draft and saves it
// whole over the revision read (1092). Taking a change out and discarding the draft save it the same way. Publishing
// applies the draft once per request id: an answer lost on the way keeps the id, so the next attempt gets the first
// publication back instead of a second one. What the server refused comes back with the change it names.
import 'dart:convert';

import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_change_set.dart';

/// The outcome of a change to the draft: the draft as saved, or the server's refusal.
typedef PlanOutcome = ({SessionChangeSet? draft, PublishRefusal? refusal});

/// The outcome of a publication: the changes applied and the booked sessions kept, or the refusal (with the change it names), or [lost]
/// when no answer came (Publish again sends the same request).
typedef PublishOutcome = ({PlanPublished? published, PublishRefusal? refusal, bool lost});

class SessionPlanCommands {
  SessionPlanCommands(this._port, {this._newId = newRequestId, bool Function(Object)? isLost})
    : _isLost = isLost ?? leftOutcomeUnknown;

  final SessionChangeSetPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// The request id of each draft revision whose publication is waiting for its answer.
  final Map<String, String> _pending = {};

  /// [change] added to the business's draft (a new draft when it has none).
  Future<PlanOutcome> plan(String workspaceId, PlanChange change) =>
      _edit(workspaceId, (changes) => [...changes, change]);

  /// [changes] added to the draft in one save, each one the draft does not hold already (a week copied twice adds its
  /// copies once).
  Future<PlanOutcome> planAll(String workspaceId, List<PlanChange> changes) => _edit(workspaceId, (held) {
    final known = {for (final c in held) jsonEncode(c.toItem())};
    return [...held, ...changes.where((c) => known.add(jsonEncode(c.toItem())))];
  });

  /// The change at [position] taken out of the draft.
  Future<PlanOutcome> withdraw(String workspaceId, int position) =>
      _edit(workspaceId, (changes) => [...changes]..removeAt(position));

  /// #3636 -- the change at [position] answers [answer] for the booked classes it touches (sent at Publish).
  Future<PlanOutcome> answer(String workspaceId, int position, BookedAnswer answer) => _edit(
    workspaceId,
    (changes) => [...changes]..[position] = changes[position].withBooked(answer),
  );

  /// The change at [position] sent on with [reason], although the time to get there is short.
  Future<PlanOutcome> goOn(String workspaceId, int position, String reason) => _edit(
    workspaceId,
    (changes) => [...changes]
      ..[position] = switch (changes[position]) {
        final DatePlanned date => date.withTravelReason(reason),
        final other => other,
      },
  );

  /// The draft [seen] with [changes] in place of its own: what a hand on the board does, and what takes it back. Refused
  /// when somebody changed the draft since it was read.
  Future<PlanOutcome> replace(String workspaceId, SessionChangeSet? seen, List<PlanChange> changes) =>
      _guarded(() => _save(workspaceId, seen, changes));

  /// Every change taken out of the draft.
  Future<PlanOutcome> discard(String workspaceId) => _edit(workspaceId, (_) => const []);

  Future<PlanOutcome> _edit(String workspaceId, List<PlanChange> Function(List<PlanChange> changes) edit) =>
      _guarded(() async {
        final held = await _port.draft(workspaceId);
        return _save(workspaceId, held, edit(held?.changes ?? const []));
      });

  Future<SessionChangeSet> _save(String workspaceId, SessionChangeSet? held, List<PlanChange> changes) =>
      _port.save(workspaceId, changes, id: held?.id, revision: held?.revision);

  Future<PlanOutcome> _guarded(Future<SessionChangeSet> Function() save) async {
    try {
      return (draft: await save(), refusal: null);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'the planner could not save its draft', error: e, stackTrace: st);
      return (draft: null, refusal: _refusalOf(e));
    }
  }

  /// [draft] published: all its changes, or none.
  Future<PublishOutcome> publish(String workspaceId, SessionChangeSet draft) async {
    final intent = '${draft.id}@${draft.revision}';
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      final published = await _port.publish(workspaceId, id: draft.id, revision: draft.revision, requestId: id);
      _pending.remove(intent);
      return (published: published, refusal: null, lost: false);
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        // the request id stays: sent again, the server answers the first publication
        TraceLogger.instance.warn('sessions', 'a publication lost its answer', error: e, stackTrace: st);
        return (published: null, refusal: null, lost: true);
      }
      TraceLogger.instance.warn('sessions', 'a publication was refused', error: e, stackTrace: st);
      _pending.remove(intent);
      return (published: null, refusal: _refusalOf(e), lost: false);
    }
  }

  PublishRefusal _refusalOf(Object e) =>
      PublishRefusal.of(code: serverErrorCode(e), details: serverErrorDetails(e), hint: serverErrorHint(e));
}
