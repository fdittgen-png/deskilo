// SPDX-License-Identifier: AGPL-3.0-or-later
//
// After leaving a business the device keeps none of its pages. Whoever ended the membership, the person or somebody else,
// the device learns it from the list of their businesses: one that was listed before and is not any more has been left.
//
// Only an answer counts. A read that fails, or that comes back after the person signed out, says nothing about a business.
// What waits on the device to be sent is kept elsewhere and stays, as do the copies of every other business and server.
import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/cache/cache_store.dart';
import '../core/cache/target_cache_store.dart';
import '../core/trace/trace_logger.dart';
import '../features/workspace/domain/workspace.dart';
import '../features/workspace/providers/business_listing_seam.dart';
import 'device_erasure_wiring.dart' show copiesNamespaceOf, forgetCopiesOf;

/// Compares each list with the one before and drops the copies of what is no longer in it.
final Override leftBusinessFromApp = businessListingProvider.overrideWith((ref) {
  final cache = ref.watch(cacheStoreProvider);
  // one list after the other: each reads what the one before has written
  var last = Future<void>.value();
  return (server, account) {
    final asked = account();
    // bound to this sign-in: an answer for somebody who signed out meanwhile touches nothing
    final store = fenceRead(cache);
    return (listed) {
      if (asked == null || account() != asked) return;
      last = last.then((_) => _ListedBefore(store).compare(server, asked, listed)).catchError((Object e, StackTrace st) {
        // the copies run out by themselves, and the next list tries again
        TraceLogger.instance.warn('cache', 'copies of a left business not dropped', error: e.runtimeType, stackTrace: st);
      });
    };
  };
});

/// The businesses each server listed last, kept beside the copies and under the same sign-in.
class _ListedBefore {
  const _ListedBefore(this._store);

  final CacheStore _store;
  static const _key = 'listed-businesses';

  /// Longer than any copy is kept.
  static const _kept = Duration(days: 365);

  /// Drops the copies of every business [server] listed before and does not list now, then keeps [listed].
  Future<void> compare(String server, String account, List<Workspace> listed) async {
    final payload = (await _store.get(_key))?.payload;
    final all = <String, Map<String, Object?>>{
      if (payload is Map)
        for (final MapEntry(:key, :value) in payload.entries)
          if (value is Map) '$key': value.cast<String, Object?>(),
    };
    final now = {
      for (final one in listed) one.id: copiesNamespaceOf(one.id, account: account, networkId: one.networkId),
    };
    final elsewhere = {
      for (final MapEntry(:key, :value) in all.entries)
        if (key != server) ...value.keys,
    };
    for (final MapEntry(key: id, value: namespace) in (all[server] ?? const <String, Object?>{}).entries) {
      if (now.containsKey(id)) continue;
      if (!elsewhere.contains(id)) {
        await forgetCopiesOf(_store, id, namespace as String?);
      } else if (namespace is String) {
        // another server lists a business of this id: only what is filed under this server goes
        await TargetCacheStore.forgetCopies(_store, namespace);
      }
    }
    await _store.put(_key, {...all, server: now}, ttl: _kept);
  }
}
