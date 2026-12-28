// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The connections with businesses on other servers, over this server's functions. Opening and accepting an invitation go
// through the server function that talks to the other server while the person waits. The text of an invitation is a secret:
// it is in the request alone, and no error of this file repeats it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/remote_link.dart';

/// [RemoteLinkRepository] over the server's functions.
class SupabaseRemoteLinkRepository implements RemoteLinkRepository {
  const SupabaseRemoteLinkRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<RemoteLinks> of(String workspaceId) async =>
      RemoteLinks.fromJson(await _client.rpc<Object?>('remote_links_v1', params: {'p_workspace_id': workspaceId}));

  @override
  Future<RemoteInvitation> invite(String workspaceId, RemoteSide side, String partyId, String requestId) async =>
      _invitationOf('remote_link_invite_v1', {
        'p_workspace_id': workspaceId,
        'p_side': side.name,
        'p_party_id': partyId,
        'p_request_id': requestId,
      });

  @override
  Future<RemoteInvitation> renew(String linkId, String requestId) =>
      _invitationOf('remote_link_renew_v1', {'p_link_id': linkId, 'p_request_id': requestId});

  /// The invitation [fn] answers.
  Future<RemoteInvitation> _invitationOf(String fn, Map<String, Object?> params) async {
    final r = JsonReader.of(await _client.rpc<Object?>(fn, params: params), context: fn);
    return (linkId: r.string('link_id'), text: r.stringOrNull('link_text'), expiresAt: r.dateTime('expires_at'));
  }

  @override
  Future<OpenedInvitation> open(String workspaceId, String text) async =>
      OpenedInvitation.fromJson(await _ask({'action': 'open', 'workspace_id': workspaceId, 'link': text.trim()}));

  @override
  Future<void> accept(String workspaceId, String text, RemoteSide side, String partyId, String requestId) => _ask({
    'action': 'accept',
    'workspace_id': workspaceId,
    'link': text.trim(),
    'side': side.name,
    'party_id': partyId,
    'request_id': requestId,
  });

  /// What the server function answers to [body]; its refusals keep their code.
  Future<Object?> _ask(Map<String, Object?> body) async {
    try {
      return (await _client.functions.invoke('business-outbox', body: body)).data;
    } on Object catch (e, st) {
      Error.throwWithStackTrace(refusalOf(e), st);
    }
  }

  /// The refusal in the answer of the server function, as the database would say it; any other failure as it came.
  @visibleForTesting
  static Object refusalOf(Object e) => switch (e) {
    FunctionException(details: {'code': final String code, 'error': final String said}) when code.isNotEmpty =>
      PostgrestException(message: said, code: code),
    _ => e,
  };

  @override
  Future<void> agree(String linkId, String seen) =>
      _client.rpc<Object?>('remote_link_agree_v1', params: {'p_link_id': linkId, 'p_seen': seen});

  @override
  Future<void> setState(String linkId, RemoteLinkWish wish) =>
      _client.rpc<Object?>('remote_link_set_state_v1', params: {'p_link_id': linkId, 'p_state': wish.name});

  @override
  Future<void> withdraw(String linkId) =>
      _client.rpc<Object?>('remote_link_withdraw_v1', params: {'p_link_id': linkId});
}
