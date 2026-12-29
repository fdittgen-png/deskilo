// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The move of a business on its own server: how far it is, and the owner's yes.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/business_connections.dart';
import '../domain/business_move.dart';
import '../domain/business_move_people.dart';
import '../domain/business_partners.dart';

/// Speaks to the server the business is on.
class SupabaseBusinessMoveRepository implements BusinessMoveRepository {
  const SupabaseBusinessMoveRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<BusinessMove> move(String workspaceId) async =>
      BusinessMove.fromJson(await _client.rpc<Object?>('business_move_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<BusinessMoved?> moved(String workspaceId) async =>
      BusinessMoved.fromJson(await _client.rpc<Object?>('business_moved_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<String> code(String workspaceId) async => JsonReader.of(
    await _client.rpc<Object?>('business_move_code_v1', params: {'p_workspace_id': workspaceId}),
    context: 'business_move_code_v1',
  ).string('code');

  @override
  Future<MoveAnswer> confirm(String code) async =>
      MoveAnswer.fromJson(await _client.rpc<Object?>('business_move_confirm_v1', params: {'p_code': code}));

  @override
  Future<MovedPeople?> people(String workspaceId) async =>
      movedPeopleFromJson(await _client.rpc<Object?>('business_move_people_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<BusinessConnections> connections(String workspaceId) async =>
      BusinessConnections.fromJson(await _client.rpc<Object?>('business_connections_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<BusinessPartners> partners(String workspaceId) async =>
      BusinessPartners.fromJson(await _client.rpc<Object?>('business_partners_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<OwnerCode> ownerCode(String workspaceId, String memberId) async => OwnerCode.fromJson(
    await _client.rpc<Object?>('business_move_owner_code_v1', params: {'p_workspace_id': workspaceId, 'p_member_id': memberId}),
  );

  @override
  Future<void> endMembership(String workspaceId, String memberId, String reason) => _client.rpc<Object?>(
    'business_move_undo_v1',
    params: {'p_workspace_id': workspaceId, 'p_member_id': memberId, 'p_reason': reason},
  );

  @override
  Future<List<String>> endedAccess() async => endedAccessFromJson(await _client.rpc<Object?>('business_access_ended_v1'));

  // the answer holds the release once there is one, so it is dropped here: the page reads it by itself
  @override
  Future<void> agree(String workspaceId, NewServerPlace place) =>
      _client.rpc<Object?>('business_move_agree_v1', params: {'p_workspace_id': workspaceId, 'p_place': place.line});
}
