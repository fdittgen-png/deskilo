// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The operator's side of the national channels, through the installation the
// app is signed in to (migration 1280).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/app_failure_from.dart';
import '../national_channels.dart';

/// [NationalChannelAuthorisations] over the server's two operator functions.
class SupabaseNationalChannelAuthorisations implements NationalChannelAuthorisations {
  SupabaseNationalChannelAuthorisations(this._client);

  final SupabaseClient _client;

  @override
  Future<List<NationalChannelIssuer>> issuers() async =>
      NationalChannelIssuer.listFromJson(await _call('instance_national_channels_v1'));

  @override
  Future<void> authorise(
    NationalChannelIssuer issuer, {
    required String reference,
    required DateTime authorisedOn,
  }) => _call('instance_national_channel_authorise_v1', {
    'p_workspace_id': issuer.workspaceId,
    'p_country': issuer.country,
    'p_vat_id': issuer.vatId,
    'p_legal_id': issuer.legalId,
    'p_connection': issuer.connection,
    'p_reference': reference.trim(),
    'p_authorised_on': isoDay(authorisedOn),
  });

  /// The answer of [fn]; whatever fails is the app's failure.
  Future<Object?> _call(String fn, [Map<String, Object?>? params]) async {
    try {
      return await _client.rpc<Object?>(fn, params: params);
    } on Object catch (e, st) {
      Error.throwWithStackTrace(appFailureFrom(e), st);
    }
  }
}
