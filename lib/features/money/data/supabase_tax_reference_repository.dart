// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert' show jsonDecode;

import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/cache/cache_store.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/instance/data/installation_tax_reference.dart';
import '../domain/rate_component_conflict.dart';

/// #2477 — the tax reference store through its definer functions (0427).
///
/// Reads go through the scoped cache, whose keys already name the
/// installation and the signed-in person; the key adds the scope of the
/// read (domain, country) and a schema generation. The cache is a copy, not
/// an authority: every successful read replaces it, and a write drops it.
class SupabaseTaxReferenceRepository
    implements TaxReferenceStore {
  SupabaseTaxReferenceRepository(this._client, this._cache);

  final SupabaseClient _client;
  final CacheStore _cache;

  static const _prefix = taxReferenceCachePrefix;

  /// #2561 L4 -- the same read a workspace context makes of its host.
  @override
  Future<TaxReferenceSet> load({TaxDomain? domain, String? country}) =>
      readInstallationTaxReference(_client, _cache,
          domain: domain, country: country);

  @override
  Future<TaxReferenceRow> setVersion(TaxVersionDraft draft) async {
    final Object? row;
    try {
      row = await _client.rpc<Object?>(
        'set_tax_reference',
        params: {
          'p_domain': draft.domain.wire,
          'p_country': draft.country,
          'p_key': draft.key,
          'p_value': draft.value.toJson(),
          'p_source': draft.source,
          'p_confirmed': draft.confirmed,
          'p_valid_from': draft.validFrom,
        },
      );
    } on Object catch (e, st) {
      final conflict = rateComponentConflictOf(e);
      if (conflict == null) rethrow;
      Error.throwWithStackTrace(conflict, st);
    }
    await _cache.invalidatePrefix(_prefix);
    return TaxReferenceRow.fromJson(row);
  }

  @override
  Future<TaxReferenceRow> confirm(String id, {String? source}) async {
    final row = await _client.rpc<Object?>(
      'confirm_tax_reference',
      params: {'p_id': id, 'p_source': source},
    );
    await _cache.invalidatePrefix(_prefix);
    return TaxReferenceRow.fromJson(row);
  }

  @override
  Future<void> withdraw(String id, String reason) async {
    await _client.rpc<Object?>(
      'withdraw_tax_reference',
      params: {'p_id': id, 'p_reason': reason},
    );
    await _cache.invalidatePrefix(_prefix);
  }
}

/// #5117 -- the server's refusal of a second split of one rate (DKL02 `rate_component_conflict`, 1226), decoded; null
/// for any other failure.
@visibleForTesting
RateComponentConflict? rateComponentConflictOf(Object error) {
  final detail = serverErrorDetails(error)?.trim() ?? '';
  if (serverErrorCode(error) != DkCode.dkl02 || !detail.startsWith('{')) return null;
  final data = jsonDecode(detail);
  if (data is! Map || data['reason'] != 'rate_component_conflict') return null;
  return RateComponentConflict('${data['key'] ?? ''}');
}
