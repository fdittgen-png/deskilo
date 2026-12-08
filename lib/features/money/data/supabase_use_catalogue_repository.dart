// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the catalogue as the server keeps it (1116): its entries are the rows of `session_entitlement_products`, read
// under the table's row policies; what a person holds is `use_catalogue_balance_v1`.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/paged_fetch.dart' show fetchAllPages;
import '../domain/use_catalogue.dart';

class SupabaseUseCatalogueRepository implements UseCatalogueRepository {
  SupabaseUseCatalogueRepository(this._client);

  final SupabaseClient _client;

  static const _table = 'session_entitlement_products';

  @override
  Future<List<CatalogueEntry>> entries(String workspaceId) async {
    final rows = await fetchAllPages(
      table: _table,
      build: () => _client
          .from(_table)
          .select(
            'id, kind, unit, name, price_minor, currency, active, legacy, sessions, validity_rule, validity_days, '
            'validity_months, share_pct, quota, quota_period, fee_rule, catalogue_item_id',
          )
          .eq('workspace_id', workspaceId)
          .order('name', ascending: true),
    );
    return [for (final row in rows) ?CatalogueEntry.fromRow(row)];
  }

  @override
  Future<TillKeyRefusal?> setTillItem(String workspaceId, String entryId, String? itemId) async {
    try {
      await _client.rpc<Object?>(
        'use_catalogue_set_till_item_v1',
        params: {'p_workspace_id': workspaceId, 'p_product_id': entryId, 'p_item_id': itemId},
      );
      return null;
    } on PostgrestException catch (e) {
      // trace-exempt: a refusal is the answer, said on the page; the server logged its cause
      return switch ((e.code, e.details?.toString() ?? '')) {
        (DkCode.dko16, final d) when d.contains('item_taken') => TillKeyRefusal.itemTaken,
        (DkCode.dko16, final d) when d.contains('not_allowed') => TillKeyRefusal.notAllowed,
        _ => TillKeyRefusal.failed,
      };
    }
  }

  @override
  Future<HeldUses> held(String workspaceId, String memberId) async =>
      HeldUses.fromJson(
        await _client.rpc<Object?>(
          'use_catalogue_balance_v1',
          params: {'p_workspace_id': workspaceId, 'p_member_id': memberId},
        ),
      );
}
