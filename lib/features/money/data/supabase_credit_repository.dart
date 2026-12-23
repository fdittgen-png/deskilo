// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show SystemColumns;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/data/retry.dart';
import '../domain/credit_product.dart';

/// #1279 — carnets over Supabase (0236, 0238).
class SupabaseCreditRepository implements CreditRepository {
  SupabaseCreditRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<CreditProduct>> fetchCreditProducts(String workspaceId) async {
    final rows = await fetchConfigurationList(table: 'credit_products', build: () => _client
        .from('credit_products')
        .select()
        .eq('workspace_id', workspaceId)
        .order('sort_order', ascending: true)
        .order('name', ascending: true)
        .order('id', ascending: true));
    return [
      for (final row in rows)
        _creditProduct(Map<String, dynamic>.from(row as Map)),
    ];
  }

  @override
  Future<void> createCreditProduct(
    String workspaceId, {
    required String name,
    required int halfDays,
    required int priceCents,
    int? validityMonths,
  }) =>
      _client.from('credit_products').insert({
        'workspace_id': workspaceId,
        'name': name,
        'half_days': halfDays,
        'price_cents': priceCents,
        'validity_months': validityMonths,
      });

  @override
  Future<void> setCreditProductActive(String productId, {required bool active}) => _client
      .from('credit_products')
      .update({'active': active}).eq('id', productId);

  @override
  Future<void> updateCreditProduct(
    String productId, {
    required String name,
    required int halfDays,
    required int priceCents,
    int? validityMonths,
  }) =>
      _client.from('credit_products').update({
        'name': name,
        'half_days': halfDays,
        'price_cents': priceCents,
        'validity_months': validityMonths,
      }).eq('id', productId);

  @override
  Future<String> sellCredit(
      String workspaceId, String memberId, String productId) async {
    // #4674 — one request id per sale, drawn once: a retry after a lost answer gets the first carnet, not a second.
    final requestId = newRequestId();
    final answer = await retryTransient(
      'sell_credit',
      () => _client.rpc<dynamic>('sell_credit_once', params: {
        'p_workspace_id': workspaceId,
        'p_member_id': memberId,
        'p_product_id': productId,
        'p_request_id': requestId,
      }),
    );
    return (answer as Map)['id'] as String;
  }

  @override
  Future<int> memberCreditBalance(String memberId, {DateTime? at}) async {
    final value = await _client.rpc<dynamic>('member_credit_balance',
        params: {'p_member_id': memberId, if (at != null) 'p_at': at.toUtc().toIso8601String()});
    return (value as num?)?.toInt() ?? 0;
  }
}

/// A row of the carnet catalogue as the app reads it.
CreditProduct _creditProduct(Map<String, dynamic> row) => CreditProduct(
  system: SystemColumns.fromRow(row),
  id: row['id'] as String,
  name: row['name'] as String? ?? '',
  halfDays: (row['half_days'] as num).toInt(),
  priceCents: (row['price_cents'] as num?)?.toInt() ?? 0,
  validityMonths: (row['validity_months'] as num?)?.toInt(),
  active: row['active'] as bool? ?? true,
  vatRateId: row['vat_rate_id'] as String? ?? '',
);
