// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 -- the client records as the server of 1197 keeps them, in memory: one answer per request id (the same id with
// another body refused, DKG07), notes over the revision read (DKO05), consents versioned per purpose, a closed page for
// whoever [closedFor] names (closed), and a write whose answer is lost after it was stored ([loseNextAnswer]).
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/members/domain/client_consent.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_reads.dart';
import 'package:deskilo/features/members/domain/client_record_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakeClientRecordRepository implements ClientRecordRepository {
  /// note id → its revisions' bodies, oldest first.
  final notes = <String, List<String>>{};
  final consents = <String, List<ClientConsent>>{};
  final records = <String, String>{};

  /// Request id → (what it asked, what it answered).
  final _requests = <String, (String, Object)>{};

  /// Customers whose page is closed to the caller.
  final closedFor = <String>{};

  /// The next write is stored and its answer lost on the way back.
  bool loseNextAnswer = false;

  /// The server is too slow: it stops every write and undoes it.
  bool stop = false;

  int sent = 0;

  static PostgrestException _refusal(String code, String message, [String? detail]) =>
      PostgrestException(message: message, code: code, details: detail);

  Future<T> _once<T extends Object>(String requestId, String body, T Function() act) async {
    sent++;
    if (stop) throw _refusal(PgCode.queryCanceled, 'canceling statement due to statement timeout');
    final seen = _requests[requestId];
    if (seen != null) {
      if (seen.$1 != body) throw _refusal(DkCode.dkg07, 'this request id was already used for a different request');
      return seen.$2 as T;
    }
    final answer = act();
    _requests[requestId] = (body, answer);
    if (loseNextAnswer) {
      loseNextAnswer = false;
      throw const SocketException('the answer was lost');
    }
    return answer;
  }

  @override
  Future<List<ClientRecordSummary>> recordsOf(String workspaceId, String memberId) async {
    if (closedFor.contains(memberId)) throw _refusal(DkCode.dkn01, 'this page is closed to you');
    return [
      for (final MapEntry(:key, :value) in records.entries)
        if (value == memberId)
          ClientRecordSummary(
            id: key,
            purpose: 'Follow-up',
            category: ClientRecordCategory.operational,
            state: ClientRecordState.active,
            revision: 1,
            reviewNeeded: true,
          ),
    ];
  }

  @override
  Future<ClientRecord> read(String workspaceId, String recordId) async {
    final member = records[recordId];
    if (member == null || closedFor.contains(member)) throw _refusal(DkCode.dkn01, 'this page is closed to you');
    return ClientRecord.fromJson({
      'id': recordId,
      'member_id': member,
      'purpose': 'Follow-up',
      'category': 'operational',
      'state': 'active',
      'revision': 1,
      'review_needed': true,
      'notes': [
        for (final MapEntry(:key, :value) in notes.entries)
          {
            'note_id': key,
            'revision': value.length,
            'category': 'operational',
            'body': value.last,
            'author_member_id': 'm-author',
            'written_by_member_id': 'm-author',
            'written_at': '2026-12-14T09:00:00Z',
          },
      ],
    });
  }

  @override
  Future<List<ClientConsent>> consentsOf(String workspaceId, String memberId) async => [...?consents[memberId]];

  @override
  Future<String> create(
    String workspaceId, {
    required String memberId,
    required String purpose,
    required ClientRecordCategory category,
    String? policyId,
    required String requestId,
  }) => _once(requestId, '$memberId|$purpose|${category.wire}|$policyId', () {
    if (closedFor.contains(memberId)) throw _refusal(DkCode.dkn01, 'this page is closed to you');
    if (category == ClientRecordCategory.sensitive && policyId == null) {
      throw _refusal(DkCode.dkx06, 'a sensitive record is kept under a policy', 'policy_required');
    }
    final id = 'record-${records.length + 1}';
    records[id] = memberId;
    return id;
  });

  @override
  Future<int> writeNote(String workspaceId, ClientNoteDraft draft, {required String requestId}) => _once(
    requestId,
    '${draft.recordId}|${draft.noteId}|${draft.expectedRevision}|${draft.body}',
    () {
      final member = records[draft.recordId];
      if (member == null || closedFor.contains(member)) throw _refusal(DkCode.dkn01, 'this page is closed to you');
      final revisions = notes.putIfAbsent(draft.noteId, () => []);
      if (revisions.length != draft.expectedRevision) {
        throw _refusal(DkCode.dko05, 'the note changed since it was read', 'note_changed');
      }
      revisions.add(draft.body);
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
  }) => _once(
    requestId,
    '$memberId|${draft.purpose}|${draft.documentVersion}|${draft.decision.wire}|$expectedVersion|${draft.evidence}',
    () {
      final list = consents.putIfAbsent(memberId, () => []);
      final latest = latestConsent(list, draft.purpose)?.version ?? 0;
      if (latest != expectedVersion) throw _refusal(DkCode.dko05, 'the consent changed since it was read', 'consent_changed');
      list.add(ClientConsent(
        purpose: draft.purpose.trim(),
        documentVersion: draft.documentVersion.trim(),
        version: latest + 1,
        decision: draft.decision,
        source: draft.evidence == null ? ConsentSource.subject : ConsentSource.staff,
        evidence: draft.evidence,
      ));
      return latest + 1;
    },
  );

  /// The list of reads and the export are proved on the store that keeps them (InMemoryClientRecords).
  @override
  Future<ClientRecordReadsPage> reads(String workspaceId, ClientRecordReadsBy by, String id, {Object? after}) =>
      throw UnimplementedError();

  @override
  Future<ClientRecordExport> export(
    String workspaceId, {
    required String memberId,
    required String reason,
    required String requestId,
  }) => throw UnimplementedError();
}
