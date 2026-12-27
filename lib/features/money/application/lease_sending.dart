// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Sends a lease and then its first amount, so that trying again goes on where the last try stopped.
import '../../../core/backend/sent_requests.dart';
import '../../../core/data/server_error.dart';
import '../../../core/ids/request_id.dart';
import '../domain/premises_lease.dart';
import 'lease_commands.dart';

/// The sending of one lease from one form. It keeps the lease as the server has it and the request of each step: the same
/// entries go out under the same id, and a second try never makes a second lease.
class LeaseSending {
  LeaseSending(this._commands, this.workspaceId, {this.lease});

  final LeaseCommands _commands;
  final String workspaceId;

  /// The lease as the server last answered it; null until it has one.
  PremisesLease? lease;

  /// The entries the server has, as text; null until a save was answered.
  String? _saved;

  /// The save that had no answer yet.
  LeaseDraft? _open;
  ({String entries, String id})? _term;

  /// Whether the server has just these entries.
  bool holds(LeaseDraft draft) => lease != null && _saved == draft.toPayload().toString();

  /// Saves [draft] and gives the lease as it is now.
  Future<PremisesLease> save(LeaseDraft draft) async {
    final entries = draft.toPayload().toString();
    if (lease case final had? when holds(draft)) return had;
    final open = _open;
    if (open != null && open.toPayload().toString() != entries) {
      // an answer was lost and the entries changed since: ask for that answer first, or a new lease would be made twice
      await _send(open);
    }
    return _send(_open ?? draft.sentAs(newRequestId(), lease: lease));
  }

  /// Sends [draft] and keeps what came of it: a refusal ends the request, a lost answer leaves it to be sent again.
  Future<PremisesLease> _send(LeaseDraft draft) async {
    _open = draft;
    try {
      final saved = await sentRequests.send(draft.requestId, () => _commands.save(workspaceId, draft));
      if (saved == null) throw StateError('the lease was not sent');
      _open = null;
      _saved = draft.toPayload().toString();
      return lease = saved;
    } on Object catch (e, st) {
      if (serverErrorCode(e) != null) _open = null;
      Error.throwWithStackTrace(e, st);
    }
  }

  /// Saves [draft] and adds its first amount as the rent from the first day, which makes the lease run.
  Future<PremisesLease> activate(LeaseDraft draft) async {
    final saved = await save(draft);
    if (saved.status != LeaseStatus.draft) return saved;
    final (:cents, :everyMonths) = draft.first!;
    final entries = '${saved.id}|${saved.revision}|$cents|$everyMonths|${draft.startsOn}';
    final term = _term?.entries == entries ? _term! : _term = (entries: entries, id: newRequestId());
    final running = await sentRequests.send(
      term.id,
      () => _commands.addTerm(
        workspaceId,
        saved,
        LeaseTermCommand(
          leaseId: saved.id,
          revision: saved.revision,
          kind: LeaseTermKind.rent,
          amountCents: cents!,
          everyMonths: everyMonths ?? 1,
          effectiveFrom: draft.startsOn,
          requestId: term.id,
        ),
      ),
    );
    if (running == null) throw StateError('the first amount was not sent');
    return lease = running;
  }
}
