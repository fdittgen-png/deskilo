// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check of a period read from the server: one call, one moment.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/period_check.dart';

/// Reads the check with the person's own rights; the server refuses who may not see the finances.
class SupabasePeriodCheckReader implements PeriodCheckReader {
  SupabasePeriodCheckReader(this._client);

  final SupabaseClient _client;

  @override
  Future<PeriodCheck> read(
    String workspaceId,
    String issuerSiteId,
    DateTime from,
    DateTime to,
  ) async => PeriodCheck.fromJson(
    await _client.rpc<Object?>(
      'period_check_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_issuer_site_id': issuerSiteId,
        'p_from': isoDay(from),
        'p_to': isoDay(to),
      },
    ),
  );
}
