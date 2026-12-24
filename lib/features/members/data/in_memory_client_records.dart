// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 (CR1) -- the client records kept in memory (the Demo's), under the rules the server of 1197 applies: one
// answer per request id, a note written over the revision read, a sensitive record kept under a policy, an archived
// record taking no note, consents versioned per purpose and a withdrawal only of a consent given. Nothing is deleted.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/client_consent.dart';
import '../domain/client_record.dart';
import '../domain/client_record_repository.dart';

class _Record {
  _Record(this.summary, this.memberId, this.author);

  ClientRecordSummary summary;
  final String memberId;

  /// The member who opened it: the record stays open to them.
  final String author;

  /// note id -> its revisions, oldest first.
  final notes = <String, List<ClientNote>>{};
}

class InMemoryClientRecords implements ClientRecordRepository {
  /// [now] stamps each note revision; [writer] names the member who writes it. [teaches] says whether that member teaches
  /// a client: somebody else's record is closed to whoever does not, an organiser among them. Null opens every record.
  InMemoryClientRecords({DateTime Function()? now, String Function()? writer, this._teaches})
    : _now = now ?? DateTime.now,
      _writer = writer ?? (() => 'demo-member');

  final DateTime Function() _now;
  final String Function() _writer;
  final bool Function(String workspaceId, String memberId)? _teaches;

  /// workspace -> record id -> record.
  final Map<String, Map<String, _Record>> _records = {};

  /// workspace -> member -> every consent version.
  final Map<String, Map<String, List<ClientConsent>>> _consents = {};

  /// request id -> what it asked, what it answered.
  final Map<String, (String, Object)> _requests = {};
  int _next = 0;

  static PostgrestException _refused(String code, String message, [String? detail]) =>
      PostgrestException(message: 'client record: $message', code: code, details: detail);

  Map<String, _Record> _of(String workspaceId) => _records.putIfAbsent(workspaceId, () => {});

  /// Whether the reader may open [r]: they wrote it, or they teach its client.
  bool _opens(String workspaceId, _Record r) =>
      r.author == _writer() || (_teaches?.call(workspaceId, r.memberId) ?? true);

  _Record _record(String workspaceId, String recordId) {
    final r = _of(workspaceId)[recordId];
    // a record that is closed reads as one that is not there
    if (r == null || !_opens(workspaceId, r)) throw _refused(DkCode.dkn01, 'closed');
    return r;
  }

  T _once<T extends Object>(String requestId, String body, T Function() act) {
    final seen = _requests[requestId];
    if (seen != null) {
      if (seen.$1 != body) throw _refused(DkCode.dkg07, 'request id reused for another request');
      return seen.$2 as T;
    }
    final answer = act();
    _requests[requestId] = (body, answer);
    return answer;
  }

  @override
  Future<List<ClientRecordSummary>> recordsOf(String workspaceId, String memberId) async => [
    for (final r in _of(workspaceId).values)
      if (r.memberId == memberId && _opens(workspaceId, r)) r.summary,
  ];

  @override
  Future<ClientRecord> read(String workspaceId, String recordId) async {
    final r = _record(workspaceId, recordId);
    return ClientRecord(
      summary: r.summary,
      memberId: r.memberId,
      notes: [for (final revisions in r.notes.values) revisions.last],
    );
  }

  @override
  Future<List<ClientConsent>> consentsOf(String workspaceId, String memberId) async => [
    ...?_consents[workspaceId]?[memberId],
  ];

  @override
  Future<String> create(
    String workspaceId, {
    required String memberId,
    required String purpose,
    required ClientRecordCategory category,
    String? policyId,
    required String requestId,
  }) async => _once(requestId, '$workspaceId|$memberId|$purpose|${category.wire}|$policyId', () {
    final trimmed = purpose.trim();
    if (trimmed.isEmpty || trimmed.length > ClientRecordLimits.purpose || category == ClientRecordCategory.unknown) {
      throw _refused(DkCode.dko01, 'invalid', 'invalid');
    }
    if (category == ClientRecordCategory.sensitive && policyId == null) {
      throw _refused(DkCode.dkx06, 'a sensitive record is kept under a policy', 'policy_required');
    }
    final id = '$workspaceId-client-record-${_next++}';
    _of(workspaceId)[id] = _Record(
      ClientRecordSummary(
        id: id,
        purpose: trimmed,
        category: category,
        state: ClientRecordState.active,
        revision: 1,
        reviewNeeded: policyId == null,
      ),
      memberId,
      _writer(),
    );
    return id;
  });

  @override
  Future<int> writeNote(String workspaceId, ClientNoteDraft draft, {required String requestId}) async => _once(
    requestId,
    '$workspaceId|${draft.recordId}|${draft.noteId}|${draft.expectedRevision}|${draft.category.wire}|${draft.body}',
    () {
      final r = _record(workspaceId, draft.recordId);
      if (!draft.sendable) throw _refused(DkCode.dko01, 'invalid', 'invalid');
      if (r.summary.state == ClientRecordState.archived) {
        throw _refused(DkCode.dko01, 'the record is archived', 'record_archived');
      }
      if (draft.category == ClientRecordCategory.sensitive && r.summary.category != ClientRecordCategory.sensitive) {
        throw _refused(DkCode.dkx06, 'a sensitive note lives in a sensitive record', 'policy_required');
      }
      final revisions = r.notes[draft.noteId] ?? [];
      if (revisions.length != draft.expectedRevision) {
        throw _refused(DkCode.dko05, 'the note changed since it was read', 'note_changed');
      }
      r.notes[draft.noteId] = revisions;
      final writer = _writer();
      revisions.add(
        ClientNote(
          noteId: draft.noteId,
          revision: revisions.length + 1,
          category: draft.category,
          body: draft.body,
          authorMemberId: revisions.isEmpty ? writer : revisions.first.authorMemberId,
          writtenByMemberId: writer,
          writtenAt: _now(),
        ),
      );
      return revisions.length;
    },
  );

  @override
  Future<int> recordConsent(
    String workspaceId,
    String memberId,
    ConsentDraft draft, {
    required int expectedVersion,
    required String requestId,
  }) async => _once(
    requestId,
    '$workspaceId|$memberId|${draft.purpose}|${draft.documentVersion}|${draft.decision.wire}|$expectedVersion|'
        '${draft.evidence}',
    () {
      final all = _consents.putIfAbsent(workspaceId, () => {}).putIfAbsent(memberId, () => []);
      final problems = checkConsent(draft, byStaff: draft.evidence != null, consents: all);
      if (problems.contains(ConsentProblem.nothingToWithdraw)) {
        throw _refused(DkCode.dko01, 'only a consent given is withdrawn', 'nothing_to_withdraw');
      }
      if (problems.isNotEmpty || draft.decision == ConsentDecision.unknown) {
        throw _refused(DkCode.dko01, 'invalid', 'invalid');
      }
      final latest = latestConsent(all, draft.purpose)?.version ?? 0;
      if (latest != expectedVersion) {
        throw _refused(DkCode.dko05, 'the consent changed since it was read', 'consent_changed');
      }
      all.add(
        ClientConsent(
          purpose: draft.purpose.trim(),
          documentVersion: draft.documentVersion.trim(),
          version: latest + 1,
          decision: draft.decision,
          source: draft.evidence == null ? ConsentSource.subject : ConsentSource.staff,
          evidence: draft.evidence?.trim(),
        ),
      );
      return latest + 1;
    },
  );
}
