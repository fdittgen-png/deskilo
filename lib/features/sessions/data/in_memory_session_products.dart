// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- the products kept in memory (the Demo's, and the tests'), under the server's rules (1073, 1077):
// the table's checks, one active product per services-catalogue item, and a change refused over a revision that moved.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/pg_code.dart';
import '../../../core/text/collation.dart';
import '../domain/session_products.dart';

class InMemorySessionProducts implements SessionProductRepository {
  /// [products] are those each business starts with (the Demo's), by business.
  InMemorySessionProducts({
    Map<String, List<SessionProduct>> products = const {},
  }) : _products = {
         for (final e in products.entries) e.key: [...e.value],
       };

  final Map<String, List<SessionProduct>> _products;
  int _next = 0;

  @override
  Future<List<SessionProduct>> products(String workspaceId) async =>
      [...(_products[workspaceId] ?? const [])]
        ..sort((a, b) => compareNames(a.name, b.name));

  @override
  Future<SessionProduct> saveProduct(
    String workspaceId,
    SessionProductDraft draft, {
    String? id,
    int? expectedRevision,
  }) async {
    final all = _products.putIfAbsent(workspaceId, () => []);
    final d = draft.normalised;
    if (SessionProductRules.problems(d).isNotEmpty) {
      throw const PostgrestException(
        message: 'check: session product',
        code: PgCode.checkViolation,
      );
    }
    final at = id == null ? -1 : all.indexWhere((p) => p.id == id);
    if (id != null && (at < 0 || all[at].revision != expectedRevision)) {
      throw const PostgrestException(message: 'session product moved', code: sessionProductMovedCode);
    }
    final saved = SessionProduct(
      id: id ?? 'session-product-${++_next}',
      kind: d.kind,
      name: d.name,
      sessions: d.sessions,
      quotaPeriod: d.quotaPeriod,
      quota: d.quota,
      validityDays: d.validityDays,
      categoryIds: d.categoryIds,
      priceMinor: d.priceMinor,
      currency: d.currency,
      catalogueItemId: d.catalogueItemId,
      active: at < 0 || all[at].active,
      revision: at < 0 ? 1 : all[at].revision + 1,
    );
    _oneActivePerItem(all, saved);
    if (at < 0) {
      all.add(saved);
    } else {
      all[at] = saved;
    }
    return saved;
  }

  @override
  Future<SessionProduct> setProductActive(
    String workspaceId,
    String id, {
    required bool active,
    required int expectedRevision,
  }) async {
    final all = _products.putIfAbsent(workspaceId, () => []);
    final at = all.indexWhere((p) => p.id == id);
    if (at < 0 || all[at].revision != expectedRevision) {
      throw const PostgrestException(message: 'session product moved', code: sessionProductMovedCode);
    }
    final p = all[at];
    final saved = SessionProduct(
      id: p.id,
      kind: p.kind,
      name: p.name,
      sessions: p.sessions,
      quotaPeriod: p.quotaPeriod,
      quota: p.quota,
      validityDays: p.validityDays,
      categoryIds: p.categoryIds,
      priceMinor: p.priceMinor,
      currency: p.currency,
      catalogueItemId: p.catalogueItemId,
      active: active,
      revision: p.revision + 1,
    );
    _oneActivePerItem(all, saved);
    all[at] = saved;
    return saved;
  }

  // 1077: one active product per services-catalogue item, so the till knows what it sells
  void _oneActivePerItem(List<SessionProduct> all, SessionProduct saved) {
    final item = saved.catalogueItemId;
    if (!saved.active || item == null) return;
    if (all.any(
      (p) => p.id != saved.id && p.active && p.catalogueItemId == item,
    )) {
      throw const PostgrestException(
        message: 'one active product per catalogue item',
        code: PgCode.uniqueViolation,
      );
    }
  }
}
