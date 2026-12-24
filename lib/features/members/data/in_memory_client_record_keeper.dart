// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The client records kept in memory, as the disposal and the holds ask for them: both work on the very records a client's
// tab shows, so that what is disposed of is gone there too.
import '../domain/client_record.dart';
import '../domain/client_record_disposal.dart';
import 'in_memory_client_record_disposal.dart';
import 'in_memory_client_record_holds.dart';
import 'in_memory_client_records.dart';

/// The records of [_store] under the policies of the business.
class InMemoryClientRecordKeeper implements HoldableRecords {
  const InMemoryClientRecordKeeper(this._store, {required this._policies, required this._nameOf});

  final InMemoryClientRecords _store;
  final List<DisposalPolicy> Function(String workspaceId) _policies;

  /// A client's name; null when there is none.
  final String? Function(String memberId) _nameOf;

  @override
  Iterable<DisposalPolicy> policiesOf(String workspaceId) => _policies(workspaceId);

  @override
  Iterable<DisposableRecord> recordsOf(String workspaceId) {
    final policies = {for (final p in _policies(workspaceId)) p.id: p};
    return [
      for (final r in _store.stored(workspaceId))
        DisposableRecord(
          recordId: r.summary.id,
          memberId: r.memberId,
          memberName: _nameOf(r.memberId) ?? '',
          category: r.summary.category,
          state: r.summary.state,
          createdAt: r.createdAt,
          revision: r.summary.revision,
          noteRevisions: r.noteRevisions,
          policy: policies[r.policyId],
          policyVersion: r.policyVersion,
          lastContactAt: r.lastNoteAt,
        ),
    ];
  }

  @override
  void putUnder(String workspaceId, String recordId, DisposalPolicy policy) =>
      _store.change(workspaceId, recordId, policy: (id: policy.id, version: policy.version));

  @override
  void dispose(String workspaceId, String recordId, DisposalAction action) => switch (action) {
    DisposalAction.anonymise || DisposalAction.erase => _store.remove(workspaceId, recordId),
    DisposalAction.archive => _store.change(workspaceId, recordId, state: ClientRecordState.archived),
    DisposalAction.unknown => throw StateError('no such action'),
  };
}
