// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a link between two businesses gives, read from the server, and a new record from a code.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/business_link.dart';

/// [BusinessLinkRepository] over the server's functions.
class SupabaseBusinessLinkRepository implements BusinessLinkRepository {
  const SupabaseBusinessLinkRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<BusinessCard> card(String linkId) async {
    final answer = await _client.rpc<Object?>('business_card_v1', params: {'p_link_id': linkId});
    return BusinessCard.fromJson(JsonReader.of(answer, context: 'business_card_v1'));
  }

  @override
  Future<String> write(String linkId, String body) async {
    const fn = 'open_linked_business_conversation_v1';
    final answer = await _client.rpc<Object?>(
      fn,
      params: {'p_link_id': linkId, 'p_body': body, 'p_expected_account': _client.auth.currentUser?.id},
    );
    if (answer is! String || answer.isEmpty) throw JsonShapeException(fn, 'conversation', 'String', '${answer.runtimeType}');
    return answer;
  }

  @override
  Future<List<LinkedRentals>> rentalsOf(String workspaceId) async {
    const fn = 'linked_rentals_v1';
    final rows = await _client.rpc<Object?>(fn, params: {'p_workspace_id': workspaceId});
    if (rows is! List) throw JsonShapeException(fn, 'links', 'List', '${rows.runtimeType}');
    return [for (final row in rows) LinkedRentals.fromJson(JsonReader.of(row, context: fn))];
  }

  @override
  Future<NewLinkedRecord> newRecord(String workspaceId, NewLinkedRecordKind kind, String code, String requestId) async {
    const fn = 'link_new_record_by_code_v1';
    final answer = await _client.rpc<Object?>(
      fn,
      params: {'p_workspace_id': workspaceId, 'p_kind': kind.wire, 'p_code': code, 'p_request_id': requestId},
    );
    return NewLinkedRecord.fromJson(JsonReader.of(answer, context: fn));
  }
}
