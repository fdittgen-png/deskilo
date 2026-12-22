// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2561 L4 -- reading an installation's tax reference rows through ITS OWN
// client. The store (`features/money/data`) reads and writes the rows of the
// installation the app is signed in to; a workspace context reads the rows of
// the selected workspace's host with the same read, under the context's cache
// namespace, and falls back to the copy bundled with the app -- never to
// another installation's rows.
//
// The rows are more than one server answer holds (it cuts at its own row cap
// and says nothing), so they are read page by page.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../cache/cache_store.dart';
import '../../cache/cached_fetch.dart';
import '../../cache/target_cache_store.dart';
import '../../data/paged_fetch.dart';
import '../../trace/trace_logger.dart';
import '../tax_reference_bundle_asset.dart';

part 'installation_tax_reference.g.dart';

/// The cache prefix of every tax reference read; a write drops it. Its
/// generation moved on when the read became complete: an entry written before
/// may hold a cut answer.
const taxReferenceCachePrefix = 'tax_reference:v2:';

/// Rows asked per request: the server's usual cap, so the whole reference is
/// two pages and the empty one that ends the read.
const _taxReferencePageSize = 1000;

/// The rows [client]'s installation holds (0427 `tax_reference_history`),
/// optionally of one [domain] / [country], read to the last page and cached as
/// one entry. The server orders by the unique key of a version (domain,
/// country, key, day), so no row repeats or is skipped between two pages. The
/// network answers first; the [cache] only stands in for an outage.
Future<TaxReferenceSet> readInstallationTaxReference(
  SupabaseClient client,
  CacheStore cache, {
  TaxDomain? domain,
  String? country,
}) {
  final c = country?.trim().toUpperCase();
  return cachedFetch<TaxReferenceSet>(
    cache: cache,
    key: '$taxReferenceCachePrefix${domain?.wire ?? '*'}:${c ?? '*'}',
    ttl: const Duration(hours: 12),
    mode: CacheReadMode.networkFirst,
    fetchRaw: () => fetchAllPages(
      table: 'tax_reference_history',
      pageSize: _taxReferencePageSize,
      build: () => client.rpc<PostgrestList>(
        'tax_reference_history',
        params: {'p_domain': domain?.wire, 'p_country': c, 'p_key': null},
      ),
    ),
    parse: TaxReferenceSet.parse,
  );
}

/// A [TaxReferenceSource] that never leaves a country without the rule of when
/// its tax falls due: a country whose `tax_point` rows are missing from the
/// answer of [primary] gets those of the [bundled] copy. Without them a French
/// business would be told its tax falls due on the invoice, where its law says
/// on the payment. An empty answer stays empty: its reader decides.
class TaxPointCompletedSource implements TaxReferenceSource {
  /// Completes [primary] from [bundled].
  TaxPointCompletedSource(this.primary, this.bundled);

  /// The rows that count: the installation's own.
  final TaxReferenceSource primary;

  /// Reads the copy that ships with the app.
  final Future<TaxReferenceSet> Function() bundled;

  @override
  Future<TaxReferenceSet> load({TaxDomain? domain, String? country}) async {
    final set = await primary.load(domain: domain, country: country);
    if (set.isEmpty || (domain != null && domain != TaxDomain.taxPoint)) return set;
    final known = {
      for (final row in set.rows)
        if (row.domain == TaxDomain.taxPoint) row.country,
    };
    final asked = country?.trim().toUpperCase();
    final TaxReferenceSet copy;
    try {
      copy = await bundled();
    } on Object catch (e, st) {
      // the installation's own rows still answer everything else
      TraceLogger.instance.warn('instance', 'the bundled tax reference was not read', error: e, stackTrace: st);
      return set;
    }
    final missing = [
      for (final row in copy.rows)
        if (row.domain == TaxDomain.taxPoint &&
            !known.contains(row.country) &&
            (asked == null || row.country == asked))
          row,
    ];
    return missing.isEmpty ? set : TaxReferenceSet([...set.rows, ...missing], origin: set.origin);
  }
}

/// How a workspace context reads the tax reference of its workspace's
/// installation: its host's [client], its cache namespace.
typedef WorkspaceTaxReferenceReader = Future<TaxReferenceSet> Function(
  SupabaseClient client,
  String cacheNamespace,
);

class _InstallationRows implements TaxReferenceSource {
  _InstallationRows(this._client, this._cache);

  final SupabaseClient _client;
  final CacheStore _cache;

  @override
  Future<TaxReferenceSet> load({TaxDomain? domain, String? country}) =>
      readInstallationTaxReference(_client, _cache,
          domain: domain, country: country);
}

/// The installation's rows; the bundled copy when it cannot answer or holds
/// none.
@Riverpod(keepAlive: true)
WorkspaceTaxReferenceReader workspaceTaxReferenceReader(Ref ref) {
  final cache = ref.watch(cacheStoreProvider);
  final bundled = ref.watch(taxReferenceBundleLoaderProvider);
  return (client, namespace) async {
    final set = await TaxPointCompletedSource(
      BundledFallbackTaxReferenceSource(
        _InstallationRows(client, TargetCacheStore(cache, namespace)),
        bundled,
      ),
      bundled,
    ).load();
    return set.isEmpty ? bundled() : set;
  };
}
