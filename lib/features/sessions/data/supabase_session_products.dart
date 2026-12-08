// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- the products as the server keeps them (`session_entitlement_products`, 1073). Whoever manages the
// services writes the table under its row policies; a change names the revision it was read at and raises it, so a change
// made over someone else's is refused (no row answers) instead of written over it.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart' show fetchAllPages;
import '../domain/session_products.dart';

class SupabaseSessionProducts implements SessionProductRepository {
  SupabaseSessionProducts(this._client);

  final SupabaseClient _client;

  static const _table = 'session_entitlement_products';

  @override
  Future<List<SessionProduct>> products(String workspaceId) async {
    final rows = await fetchAllPages(
      table: _table,
      build: () => _client
          .from(_table)
          .select()
          .eq('workspace_id', workspaceId)
          // #4718: the catalogue also holds the coworking passes and memberships, counted in half-days
          .eq('unit', 'session')
          .order('name', ascending: true),
    );
    return [for (final row in rows) ?SessionProduct.fromRow(row)];
  }

  @override
  Future<SessionProduct> saveProduct(
    String workspaceId,
    SessionProductDraft draft, {
    String? id,
    int? expectedRevision,
  }) async {
    final values = draft.toRow();
    if (id == null) {
      return SessionProduct.fromRow(
        await _client
            .from(_table)
            .insert({'workspace_id': workspaceId, ...values})
            .select()
            .single(),
      )!;
    }
    return _changed(workspaceId, id, expectedRevision!, values);
  }

  @override
  Future<SessionProduct> setProductActive(
    String workspaceId,
    String id, {
    required bool active,
    required int expectedRevision,
  }) => _changed(workspaceId, id, expectedRevision, {'active': active});

  Future<SessionProduct> _changed(
    String workspaceId,
    String id,
    int expectedRevision,
    Map<String, Object?> values,
  ) async {
    final rows = await _client
        .from(_table)
        .update({...values, 'revision': expectedRevision + 1})
        .eq('workspace_id', workspaceId)
        .eq('id', id)
        .eq('revision', expectedRevision)
        .select();
    if (rows.isEmpty) {
      throw const PostgrestException(message: 'session product moved', code: sessionProductMovedCode);
    }
    return SessionProduct.fromRow(rows.first)!;
  }
}
