// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3294 step 4 — the item figures over Supabase (`kpi_item_margins`, 0675).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/kpi_items.dart';
import 'kpi_answer.dart';

class SupabaseItemKpiRepository implements ItemKpiRepository {
  SupabaseItemKpiRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ItemMarginsKpi> quality(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async => itemMarginsFromJson(
    await kpiAnswer(_client, 'kpi_item_margins', {'p_workspace_id': workspaceId, 'p_from': fromMonth, 'p_to': toMonth}),
  );
}
