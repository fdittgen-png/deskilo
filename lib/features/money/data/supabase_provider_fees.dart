// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the fees of the payment providers are taxed, read and written on the server.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/app_failure_from.dart';
import '../domain/provider_fees.dart';

/// The choices with the person's own rights; the server decides who may read and who may choose.
class SupabaseProviderFeeRepository implements ProviderFeeRepository {
  const SupabaseProviderFeeRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ProviderFeeSetup> fetch(String workspaceId) async => ProviderFeeSetup.fromJson(
    await _client.rpc<Object?>('provider_fee_kinds_v1', params: {'p_workspace_id': workspaceId}),
  );

  @override
  Future<void> choose(
    String workspaceId, {
    required PaymentProvider provider,
    required ProviderFeeKind kind,
    required DateTime from,
    required String requestId,
  }) async {
    try {
      await _client.rpc<Object?>(
        'set_provider_fee_kind_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_provider': provider.wireName,
          'p_kind': kind.wire,
          'p_effective_from': isoDay(from),
          'p_request_id': requestId,
        },
      );
    } on Object catch (e, st) {
      Error.throwWithStackTrace(appFailureFrom(e), st);
    }
  }
}
