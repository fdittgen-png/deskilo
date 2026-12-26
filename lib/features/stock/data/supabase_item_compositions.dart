// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/item_composition.dart';
import 'stock_rpc.dart';

/// What items are made of, read and saved by the server's two functions. An answer of the wrong shape throws; it is never
/// shown as an item without components.
class SupabaseItemCompositions implements ItemCompositions {
  SupabaseItemCompositions(this._client);

  final SupabaseClient _client;

  StockRpc get _rpc => StockRpc(_client);

  @override
  Future<List<ItemComposition>> compositions(String workspaceId, String itemId) async => [
    for (final row in await _rpc.list('item_compositions_v1', {'p_workspace_id': workspaceId, 'p_item_id': itemId}))
      ItemComposition.fromJson(row),
  ];

  @override
  Future<int> save(
    String workspaceId, {
    required String itemId,
    required String? variantId,
    required int expectedRevision,
    required String requestId,
    required List<CompositionPartDraft> parts,
  }) async => JsonReader.of(
    await _rpc.object('save_item_composition_v1', {
      'p_workspace_id': workspaceId,
      'p_item_id': itemId,
      'p_variant_id': variantId,
      'p_expected_revision': expectedRevision,
      'p_request_id': requestId,
      'p_parts': [for (final p in parts) p.toJson()],
    }),
    context: 'save_item_composition_v1',
  ).integer('revision');
}
