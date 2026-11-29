// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4521 -- `supplier_item_terms_v1` as the app's reader of an article's purchasing terms.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/stock_variants.dart';
import '../domain/supplier_terms_reader.dart';
import 'stock_rpc.dart';

class SupabaseSupplierTermsReader implements SupplierTermsReader {
  const SupabaseSupplierTermsReader(this._client);

  final SupabaseClient _client;

  @override
  Future<MappedTerms?> termsFor(String workspaceId, {required String supplierId, required String itemId, String? variantId}) async {
    final answer = await StockRpc(_client).run('supplier_item_terms_v1', {
      'p_workspace_id': workspaceId,
      'p_supplier_id': supplierId,
      'p_item_id': itemId,
      'p_variant_id': variantId,
    }, what: 'the terms of a supplier article');
    if (answer == null) return null;
    final r = JsonReader.of(answer, context: 'supplier_item_terms_v1');
    return MappedTerms(
      mappingId: r.string('mapping_id'),
      articleRef: r.string('article_ref'),
      purchaseUnit: r.stringOrNull('purchase_unit'),
      terms: MappingTerms(
        description: r.stringOrNull('purchase_description'),
        netPriceCents: r.intOrNull('net_price_cents'),
        priceCurrency: r.stringOrNull('price_currency'),
        minOrderQuantity: r.doubleOrNull('min_order_quantity'),
        orderMultiple: r.doubleOrNull('order_multiple'),
        leadDays: r.intOrNull('lead_days'),
      ),
    );
  }
}
