// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../features/money/domain/lease_commitment.dart';

/// #2575 — the lease's expected obligations in memory, with the server's
/// arithmetic the screen shows: an allocation is at most what the occurrence
/// still expects, a reversal restores it, the same request answers the same.
class FakeLeaseCommitmentRepository implements LeaseCommitmentRepository {
  FakeLeaseCommitmentRepository([
    Map<String, List<CommitmentOccurrence>> byLease = const {},
    Map<String, String> termOf = const {},
    this.rejected = const {},
  ]) : _byLease = {for (final e in byLease.entries) e.key: [...e.value]},
       termOf = {...termOf};

  final Map<String, List<CommitmentOccurrence>> _byLease;

  /// #3785 — the term (the schedule) each occurrence was generated from, by
  /// occurrence id, as `expense_occurrences.schedule_id` holds it.
  final Map<String, String> termOf;

  /// #3785 — the occurrences a person rejected (`status = 'rejected'`): the
  /// page still lists them, nothing expects them any more.
  final Set<String> rejected;

  /// #5203 -- the contracts the business pays itself (the telephone), each its own contract: their occurrences are
  /// listed under their own id like a lease's, and the cost figures project them like a lease's terms.
  final List<({String id, int amountCents, String unit, int every, DateTime first, DateTime? endsOn})>
  businessContracts = [];

  /// #3785 — every lease's occurrences as they stand, for the space's cost
  /// figures.
  Map<String, List<CommitmentOccurrence>> get occurrencesByLease => {
    for (final e in _byLease.entries) e.key: List.unmodifiable(e.value),
  };
  final Set<String> _requests = {};
  var _next = 1;

  /// Writes the expected period of [dueOn] of the schedule [scheduleId] under its contract, once; a lease names the
  /// term it belongs to as well ([termId]).
  void addPeriod(
    String contractId, {
    required String scheduleId,
    required DateTime dueOn,
    required int cents,
    required String label,
    String? termId,
  }) {
    final list = _byLease.putIfAbsent(contractId, () => []);
    if (list.any((o) => termOf[o.id] == scheduleId && o.dueOn == dueOn)) return;
    final id = '$scheduleId-${dueOn.year}-${dueOn.month}-${dueOn.day}';
    termOf[id] = scheduleId;
    list
      ..add(
        CommitmentOccurrence(
          id: id,
          dueOn: dueOn,
          expectedCents: cents,
          matchedCents: 0,
          termLabel: label,
          termId: termId,
        ),
      )
      ..sort((a, b) => b.dueOn.compareTo(a.dueOn)); // newest first, as the server's page
  }

  /// The periods expected of the schedule [scheduleId], the earliest first.
  List<CommitmentOccurrence> periodsOf(String scheduleId) => [
    for (final list in _byLease.values)
      for (final o in list)
        if (termOf[o.id] == scheduleId && !rejected.contains(o.id)) o,
  ]..sort((a, b) => a.dueOn.compareTo(b.dueOn));

  /// Takes the periods [ids] away: nothing expects them any more.
  void removePeriods(Set<String> ids) {
    for (final list in _byLease.values) {
      list.removeWhere((o) => ids.contains(o.id));
    }
    termOf.removeWhere((id, _) => ids.contains(id));
  }

  @override
  Future<CommitmentPage> fetchCommitments(
    String workspaceId,
    String leaseId, {
    DateTime? before,
  }) async => CommitmentPage(
    occurrences: [
      for (final o in _byLease[leaseId] ?? const <CommitmentOccurrence>[])
        if (before == null || o.dueOn.isBefore(before)) o,
    ],
  );

  @override
  Future<void> matchCommitments(
    String workspaceId,
    CommitmentMatchCommand command,
  ) async {
    if (!_requests.add(command.requestId)) return;
    for (final a in command.allocations) {
      final lease = _byLease.entries.firstWhere(
        (e) => e.value.any((o) => o.id == a.occurrenceId),
        orElse: () => throw StateError('unknown occurrence'),
      );
      final i = lease.value.indexWhere((o) => o.id == a.occurrenceId);
      final o = lease.value[i];
      if (a.cents > o.remainingCents) {
        throw StateError('the amount exceeds what the occurrence still expects');
      }
      lease.value[i] = _with(
        o,
        matched: o.matchedCents + a.cents,
        matches: [
          ...o.matches,
          CommitmentMatch(
            id: 'demo-match-${_next++}',
            purchaseId: command.purchaseId,
            lineNo: a.lineNo,
            allocatedCents: a.cents,
            reference: command.purchaseId,
          ),
        ],
      );
    }
  }

  @override
  Future<void> reverseMatch(
    String workspaceId, {
    required String matchId,
    required String reason,
    required String requestId,
  }) async {
    if (!_requests.add(requestId)) return;
    for (final lease in _byLease.values) {
      for (var i = 0; i < lease.length; i++) {
        final o = lease[i];
        final m = o.matches.where((x) => x.id == matchId && !x.reversed);
        if (m.isEmpty) continue;
        lease[i] = _with(
          o,
          matched: o.matchedCents - m.first.allocatedCents,
          matches: [
            for (final x in o.matches)
              if (x.id == matchId)
                CommitmentMatch(
                  id: x.id,
                  purchaseId: x.purchaseId,
                  lineNo: x.lineNo,
                  allocatedCents: x.allocatedCents,
                  reference: x.reference,
                  reversed: true,
                )
              else
                x,
          ],
        );
        return;
      }
    }
    throw StateError('unknown or already reversed match');
  }

  @override
  Future<String?> acceptVariance(
    String workspaceId, {
    required String occurrenceId,
    required CommitmentMatch match,
    required String reason,
    required String requestId,
  }) async {
    if (!_requests.add(requestId)) return null;
    for (final lease in _byLease.values) {
      final i = lease.indexWhere((o) => o.id == occurrenceId);
      if (i < 0) continue;
      final o = lease[i];
      if (o.remainingCents > 0) {
        throw StateError('match the occurrence in full before accepting a difference');
      }
      lease[i] = _with(
        o,
        matched: o.matchedCents + match.lineUnallocatedCents,
        matches: [
          for (final x in o.matches)
            if (x.id == match.id)
              CommitmentMatch(
                id: x.id,
                purchaseId: x.purchaseId,
                lineNo: x.lineNo,
                allocatedCents: x.allocatedCents,
                reference: x.reference,
                lineGrossCents: x.lineGrossCents,
              )
            else
              x,
          CommitmentMatch(
            id: 'demo-variance-${_next++}',
            purchaseId: match.purchaseId,
            lineNo: match.lineNo,
            allocatedCents: match.lineUnallocatedCents,
            reference: match.reference,
            isVariance: true,
            reason: reason,
          ),
        ],
      );
      return null;
    }
    throw StateError('unknown occurrence');
  }

  static CommitmentOccurrence _with(
    CommitmentOccurrence o, {
    required int matched,
    required List<CommitmentMatch> matches,
  }) => CommitmentOccurrence(
    id: o.id,
    dueOn: o.dueOn,
    expectedCents: o.expectedCents,
    matchedCents: matched,
    termLabel: o.termLabel,
    termId: o.termId,
    matches: matches,
  );
}
