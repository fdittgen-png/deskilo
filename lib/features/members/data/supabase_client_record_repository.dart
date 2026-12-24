// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 (CR1) -- the client records over the RPCs of 1197. Nothing reads a table: each reader records the read on the
// server. A refusal and a lost answer pass through untouched; the commands above decide what they mean.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/client_consent.dart';
import '../domain/client_record.dart';
import '../domain/client_record_reads.dart';
import '../domain/client_record_repository.dart';

class SupabaseClientRecordRepository implements ClientRecordRepository {
  const SupabaseClientRecordRepository(this._client);

  final SupabaseClient _client;

  /// The answer of [rpc] as a list, or the shape error that says it was not one (never an empty list).
  Future<List<Object?>> _list(String rpc, Map<String, Object?> params, String context) async {
    final answer = await _client.rpc<Object?>(rpc, params: params);
    return JsonReader.of({'rows': answer}, context: context).requiredList('rows');
  }

  /// The answer of a command, as an object.
  Future<JsonReader> _command(String rpc, Map<String, Object?> params) async =>
      JsonReader.of(await _client.rpc<Object?>(rpc, params: params), context: rpc);

  @override
  Future<List<ClientRecordSummary>> recordsOf(String workspaceId, String memberId) async => [
    for (final row in await _list('client_records_of_v1', {'p_workspace_id': workspaceId, 'p_member_id': memberId},
        'client_records_of_v1'))
      ClientRecordSummary.fromJson(row),
  ];

  @override
  Future<ClientRecord> read(String workspaceId, String recordId) async => ClientRecord.fromJson(
    await _client.rpc<Object?>('client_record_read_v1', params: {'p_workspace_id': workspaceId, 'p_record_id': recordId}),
  );

  @override
  Future<List<ClientConsent>> consentsOf(String workspaceId, String memberId) async => [
    for (final row in await _list('client_consents_of_v1', {'p_workspace_id': workspaceId, 'p_member_id': memberId},
        'client_consents_of_v1'))
      ClientConsent.fromJson(row),
  ];

  @override
  Future<String> create(
    String workspaceId, {
    required String memberId,
    required String purpose,
    required ClientRecordCategory category,
    String? policyId,
    required String requestId,
  }) async => (await _command('client_record_create_v1', {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_member_id': memberId,
    'p_purpose': purpose,
    'p_category': category.wire,
    'p_retention_policy_id': policyId,
  })).string('id');

  @override
  Future<int> writeNote(String workspaceId, ClientNoteDraft draft, {required String requestId}) async =>
      (await _command('client_record_note_write_v1', {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_record_id': draft.recordId,
        'p_note_id': draft.noteId,
        'p_expected_revision': draft.expectedRevision,
        'p_category': draft.category.wire,
        'p_body': draft.body,
      })).integer('revision');

  @override
  Future<int> recordConsent(
    String workspaceId,
    String memberId,
    ConsentDraft draft, {
    required int expectedVersion,
    required String requestId,
  }) async => (await _command('client_consent_record_v1', {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_member_id': memberId,
    'p_purpose': draft.purpose,
    'p_document_version': draft.documentVersion,
    'p_decision': draft.decision.wire,
    'p_expected_version': expectedVersion,
    'p_evidence': draft.evidence,
  })).integer('version');

  @override
  Future<ClientRecordReadsPage> reads(String workspaceId, ClientRecordReadsBy by, String id, {Object? after}) async =>
      ClientRecordReadsPage.fromJson(await _client.rpc<Object?>('client_record_reads_v1', params: {
        'p_workspace_id': workspaceId,
        'p_member_id': by == ClientRecordReadsBy.client ? id : null,
        'p_reader_member_id': by == ClientRecordReadsBy.reader ? id : null,
        'p_after': after,
      }));

  @override
  Future<ClientRecordExport> export(
    String workspaceId, {
    required String memberId,
    required String reason,
    required String requestId,
  }) async => ClientRecordExport.fromJson(await _client.rpc<Object?>('client_record_export_v1', params: {
    'p_workspace_id': workspaceId,
    'p_request_id': requestId,
    'p_member_id': memberId,
    'p_reason': reason,
  }));
}
