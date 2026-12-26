// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The charge codes of a business on the server.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../domain/charge_code.dart';

/// Reads the codes with `charge_codes_v1` and writes one with `save_charge_code_v1`.
class SupabaseChargeCodeRepository implements ChargeCodeRepository {
  const SupabaseChargeCodeRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<ChargeCode>> list(String workspaceId) async {
    final raw = await _client.rpc<Object?>('charge_codes_v1', params: {'p_workspace_id': workspaceId});
    return [
      for (final one in raw is List ? raw : const <Object?>[])
        ChargeCode.fromJson(JsonReader.of(one, context: 'charge code')),
    ];
  }

  @override
  Future<ChargeCode> save(String workspaceId, ChargeCode code, {required String requestId}) async => ChargeCode.fromJson(
    JsonReader.of(
      await _client.rpc<Object?>('save_charge_code_v1', params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_code': code.toWire(),
      }),
      context: 'charge code',
    ),
  );
}
