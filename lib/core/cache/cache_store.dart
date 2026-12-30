// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../backend/reference_backend.dart';
import '../session/session_source.dart';
import '../trace/trace_logger.dart';
import 'cache_scope.dart';

part 'cache_store.g.dart';

/// Entries written under a different schema version are misses: cached
/// payloads are RAW server rows, so a build that changed a row parser's
/// expectations must re-fetch instead of feeding old-shaped rows to new
/// code (the tankstellen #3219 lesson, keyed on a manual version rather
/// than the app build since rows — unlike parsed output — only break on
/// deliberate shape changes). Bump when a cached row shape changes.
@visibleForTesting
const int cacheSchemaVersion = 2; // #2008: exact key in the envelope

/// One cached payload with its freshness envelope (the tankstellen
/// `CacheManager` shape): [isExpired] gates the fresh tier, the entry
/// itself stays retrievable as the STALE tier — the caller decides
/// whether stale is acceptable (offline fallback).
class CacheEntry {
  const CacheEntry({
    required this.payload,
    required this.storedAt,
    required this.ttl,
  });

  /// JSON-safe raw data (server rows / row bundles — never parsed
  /// domain objects).
  final Object? payload;
  final DateTime storedAt;
  final Duration ttl;

  /// How long ago it was kept, in real time: a chosen date makes nothing kept older or newer.
  Duration get age => DateTime.now().difference(storedAt);
  bool get isExpired => age > ttl;
}

/// The cache seam (ported from tankstellen's `CacheStrategy`): repos
/// read/write through this, widget tests inject an in-memory fake.
abstract class CacheStore {
  /// The entry regardless of age — null only when never cached (or
  /// unreadable). Staleness is the CALLER's decision.
  Future<CacheEntry?> get(String key);

  Future<void> put(String key, Object? payload, {required Duration ttl});

  /// Drops every entry whose key starts with [prefix] — the mutation
  /// hook: a write to the floor plan busts `plan:`/`levels:` so the
  /// next read is network-fresh.
  Future<void> invalidatePrefix(String prefix);

  /// Deletes entries older than 3× their TTL (the tankstellen eviction
  /// rule); returns how many were dropped. Runs after boot.
  Future<int> evictExpired();
}

/// File-per-key JSON cache under the app-support directory. Every IO
/// failure degrades to a cache miss / no-op — the cache may never break
/// a fetch it exists to accelerate.
@visibleForTesting
class FileCacheStore implements CacheStore {
  /// [directory] pins the cache dir (tests); production resolves the
  /// app-support directory lazily.
  FileCacheStore({Directory? directory, this.beforePublish})
      : _dir = directory;

  Directory? _dir;

  /// Test seam (#1849): awaited between the temporary file being written
  /// and it being published, so a test can order two writers, or run an
  /// invalidation, at exactly that boundary. Production passes none.
  @visibleForTesting
  final Future<void> Function(String key)? beforePublish;

  /// Which write of a key is the newest STARTED, and which was published
  /// last: a slow older writer must not publish over a newer one.
  final Map<String, int> _startedSeq = {};
  final Map<String, int> _publishedSeq = {};
  int _seq = 0;

  /// #3102 — writers of each key still in flight. The two maps above only
  /// order writers that overlap, so a key with none in flight is forgotten.
  final Map<String, int> _inFlight = {};

  /// Keys whose write order is still remembered (tests).
  @visibleForTesting
  int get trackedWrites => {..._startedSeq.keys, ..._publishedSeq.keys}.length;

  /// Invalidations seen, newest last (bounded): a write that started
  /// before one that covers its key must not publish after it.
  final List<({String prefix, int at})> _invalidations = [];
  int _tmpCounter = 0;

  static const Duration _orphanTmpAge = Duration(minutes: 10);

  bool _isTmp(File f) => f.path.endsWith('.tmp');

  /// Set after the first failed resolution (#614): path_provider has no
  /// web implementation and every fetch used to re-try and re-WARN with
  /// a full stack — the trace drowned in it. Unavailable is a state,
  /// diagnosed once.
  bool _unavailable = false;

  Future<Directory?> _cacheDir() async {
    if (_dir != null) return _dir;
    if (_unavailable) return null;
    if (kIsWeb) {
      // No disk on the web by design — cache misses, silently.
      _unavailable = true;
      return null;
    }
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory('${support.path}/cache');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      return _dir = dir;
    } on Object catch (e, st) {
      _unavailable = true;
      TraceLogger.instance.warn('cache', 'cache dir unavailable',
          error: e, stackTrace: st);
      return null;
    }
  }

  /// Slug + digest suffix: greppable on a device, and the same name on
  /// every run (#2008 — `String.hashCode` is not stable across runs).
  /// The envelope carries the exact key, so a name collision is a miss.
  @visibleForTesting
  static String fileNameFor(String key) {
    final slug = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]+'), '_');
    return '$slug-${cacheDigest('cache-file-v2', [key], 16)}.json';
  }

  static String _fileName(String key) => fileNameFor(key);

  @override
  Future<CacheEntry?> get(String key) async {
    final dir = await _cacheDir();
    if (dir == null) return null;
    final file = File('${dir.path}/${_fileName(key)}');
    try {
      if (!file.existsSync()) return null;
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map || raw['v'] != cacheSchemaVersion) {
        await file.delete();
        return null;
      }
      // #2008 — the entry must be for exactly this key (scope included).
      // Another key's file is not deleted: it is simply not this one.
      if (raw['k'] != key) return null;
      return CacheEntry(
        payload: raw['payload'],
        storedAt:
            DateTime.fromMillisecondsSinceEpoch(raw['storedAt'] as int? ?? 0),
        ttl: Duration(milliseconds: raw['ttlMs'] as int? ?? 0),
      );
    } on Object catch (e, st) {
      // Corrupt entries are deleted and read as a miss.
      TraceLogger.instance
          .warn('cache', 'unreadable entry $key', error: e, stackTrace: st);
      try {
        await file.delete();
      } on Object catch (e, st) {
        TraceLogger.instance.warn('cache', 'could not remove unreadable entry',
            error: e, stackTrace: st);
      }
      return null;
    }
  }

  @override
  Future<void> put(String key, Object? payload,
      {required Duration ttl}) async {
    final dir = await _cacheDir();
    if (dir == null) return;
    final seq = ++_seq;
    _startedSeq[key] = seq;
    _inFlight.update(key, (n) => n + 1, ifAbsent: () => 1);
    final startedAfterInvalidation = _invalidationCount;
    // A unique temporary file per write: two writers of one key never
    // share, truncate or rename each other's file.
    final tmp = File('${dir.path}/${_fileName(key)}.${++_tmpCounter}.tmp');
    try {
      await tmp.writeAsString(jsonEncode({
        'v': cacheSchemaVersion,
        'k': key,
        'storedAt': DateTime.now().millisecondsSinceEpoch,
        'ttlMs': ttl.inMilliseconds,
        'payload': payload,
      }));
      await beforePublish?.call(key);
      // Publication boundary: still the newest write of this key, and
      // nothing that covers this key was invalidated since it started.
      final superseded = (_startedSeq[key] ?? 0) > seq ||
          (_publishedSeq[key] ?? 0) > seq;
      if (superseded || _invalidatedSince(startedAfterInvalidation, key)) {
        await _deleteQuietly(tmp);
        return;
      }
      // Atomic swap: a killed app never leaves a half-written entry.
      await tmp.rename('${dir.path}/${_fileName(key)}');
      _publishedSeq[key] = seq;
    } on Object catch (e, st) {
      TraceLogger.instance
          .warn('cache', 'write failed for $key', error: e, stackTrace: st);
      await _deleteQuietly(tmp);
    } finally {
      final left = (_inFlight[key] ?? 1) - 1;
      if (left > 0) {
        _inFlight[key] = left;
      } else {
        _inFlight.remove(key);
        _startedSeq.remove(key);
        _publishedSeq.remove(key);
      }
    }
  }

  int _invalidationCount = 0;

  bool _invalidatedSince(int count, String key) {
    final recent = _invalidations.where((i) => i.at > count);
    return recent.any((i) => key.startsWith(i.prefix));
  }

  Future<void> _deleteQuietly(File file) async {
    try {
      if (file.existsSync()) await file.delete();
    } on Object catch (e, st) {
      TraceLogger.instance.warn('cache', 'could not remove a temporary entry',
          error: e, stackTrace: st);
    }
  }

  @override
  Future<void> invalidatePrefix(String prefix) async {
    final dir = await _cacheDir();
    if (dir == null) return;
    final filePrefix =
        prefix.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]+'), '_');
    // Writes already past their temporary file must not publish after this.
    _invalidations.add((prefix: prefix, at: ++_invalidationCount));
    if (_invalidations.length > 64) _invalidations.removeAt(0);
    _publishedSeq.removeWhere((k, _) => k.startsWith(prefix));
    try {
      // #3102 — listed asynchronously: this runs on every realtime-driven
      // invalidation, and a synchronous listing blocked the UI isolate.
      await for (final file in dir.list().where((e) => e is File).cast<File>()) {
        // An in-flight writer's temporary file is the writer's own.
        if (_isTmp(file)) continue;
        final name = file.uri.pathSegments.last;
        if (name.startsWith(filePrefix)) await file.delete();
      }
    } on Object catch (e, st) {
      TraceLogger.instance.warn('cache', 'invalidate $prefix failed',
          error: e, stackTrace: st);
    }
  }

  @override
  Future<int> evictExpired() async {
    final dir = await _cacheDir();
    if (dir == null) return 0;
    var evicted = 0;
    try {
      for (final file in dir.listSync().whereType<File>()) {
        if (_isTmp(file)) {
          // An orphan (a killed writer) goes; a fresh one is somebody's
          // write in progress and is left alone.
          try {
            if (DateTime.now().difference(file.statSync().modified) >
                _orphanTmpAge) {
              await file.delete();
              evicted++;
            }
          } on Object catch (e, st) {
            TraceLogger.instance.warn('cache', 'orphan temporary entry',
                error: e, stackTrace: st);
          }
          continue;
        }
        try {
          final raw = jsonDecode(await file.readAsString());
          // #2008 — a legacy or foreign-format entry is dropped, never
          // migrated into a namespace it was not written for.
          if (raw is! Map || raw['v'] != cacheSchemaVersion) {
            await file.delete();
            evicted++;
            continue;
          }
          final storedAt = DateTime.fromMillisecondsSinceEpoch(
              raw['storedAt'] as int? ?? 0);
          final ttl = Duration(milliseconds: raw['ttlMs'] as int? ?? 0);
          if (DateTime.now().difference(storedAt) > ttl * 3) {
            await file.delete();
            evicted++;
          }
        } on Object catch (e, st) {
          TraceLogger.instance.warn('cache', 'evicting unreadable entry',
              error: e, stackTrace: st);
          await file.delete();
          evicted++;
        }
      }
    } on Object catch (e, st) {
      TraceLogger.instance
          .warn('cache', 'eviction sweep failed', error: e, stackTrace: st);
    }
    return evicted;
  }
}

/// Every key, named after the backend and the signed-in user.
///
/// The scoping lives HERE and not at the call sites on purpose: the call
/// sites are three repositories today and will be more, and a call site
/// that forgets the prefix is the whole of #1124. A decorator cannot be
/// forgotten by the next repository, because the next repository does not
/// get to see the unscoped store.
///
/// Signed out, [CacheScopeResolver] answers null and this store stops
/// being a cache: reads miss, writes are dropped. An anonymous session
/// has no rows worth persisting, and anything it did persist would be
/// read by whoever signs in next.
class ScopedCacheStore implements CacheStore {
  ScopedCacheStore(this._inner, this._scope);

  final CacheStore _inner;

  /// Read at every call, never captured: the principal changes under a
  /// long-lived store, and a scope resolved once at construction would
  /// keep naming the user who was signed in when the app started.
  final String? Function() _scope;

  @override
  Future<CacheEntry?> get(String key) async {
    final scope = _scope();
    if (scope == null) return null;
    return _inner.get('$scope$key');
  }

  @override
  Future<void> put(String key, Object? payload,
      {required Duration ttl}) async {
    final scope = _scope();
    if (scope == null) return;
    await _inner.put('$scope$key', payload, ttl: ttl);
  }

  @override
  Future<void> invalidatePrefix(String prefix) async {
    final scope = _scope();
    if (scope == null) return;
    await _inner.invalidatePrefix('$scope$prefix');
  }

  @override
  Future<int> evictExpired() => _inner.evictExpired();

  /// Removes [key] as filed under [scope] — for a fence that finds, after
  /// its write landed, that its session had ended meanwhile.
  Future<void> dropUnder(String scope, String key) =>
      _inner.invalidatePrefix('$scope$key');

  /// The scope as it stands RIGHT NOW — what a fence compares itself
  /// against. Reading it is the same call as every other one makes.
  String? get currentScope => _scope();

  /// This store, pinned to the principal of this instant (#1557).
  ///
  /// Resolving the scope at every call is right for a SEQUENCE of calls
  /// and wrong for one asynchronous read: a request that starts as A and
  /// lands after B has signed in would be filed under B. A fence takes
  /// the scope and the session generation as VALUES when the read
  /// starts, and re-reads them at write time to compare — a mismatch
  /// drops the operation instead of misfiling it. Nothing is captured at
  /// construction: the fence still asks this store for the current scope
  /// every time.
  CacheStore fenced() =>
      _FencedCacheStore(this, _scope(), CacheSession.instance.generation);

  /// Drops everything this principal cached, on this backend. The empty
  /// prefix is every key in the scope and no key outside it — which is
  /// why sign-out can call it without disturbing a second account whose
  /// entries are on the same disk.
  ///
  /// Call it BEFORE the sign-out completes: afterwards there is no
  /// principal, the scope is null, and this becomes a no-op that looks
  /// like it worked.
  Future<void> wipeScope() => invalidatePrefix('');
}

/// A [ScopedCacheStore] bound to the session a read STARTED under
/// (#1557). Outside that session every operation is dropped: no write
/// lands in the next principal's scope, no `cacheable == false`
/// invalidation reaches its entries, and none of its entries is served
/// as the old read's stale fallback.
class _FencedCacheStore implements CacheStore {
  _FencedCacheStore(this._store, this._scope, this._generation);

  final ScopedCacheStore _store;
  final String? _scope;
  final int _generation;

  /// Signed out at the start is never current: that read had no scope to
  /// come back to, and the scope it would find now belongs to somebody
  /// else.
  bool get _stillCurrent =>
      _scope != null &&
      _scope == _store.currentScope &&
      _generation == CacheSession.instance.generation;

  /// Checked before AND after the disk read: a session that ended while
  /// the read was suspended must not deliver the old context's entry to a
  /// consumer that already belongs to the new one.
  @override
  Future<CacheEntry?> get(String key) async {
    if (!_stillCurrent) return null;
    final entry = await _store.get(key);
    return _stillCurrent ? entry : null;
  }

  /// A write that landed after its session ended is taken back out: the
  /// sweep that ended the session may already have passed.
  @override
  Future<void> put(String key, Object? payload,
      {required Duration ttl}) async {
    if (!_stillCurrent) return;
    await _store.put(key, payload, ttl: ttl);
    final scope = _scope;
    if (!_stillCurrent && scope != null) {
      await _store.dropUnder(scope, key);
    }
  }

  @override
  Future<void> invalidatePrefix(String prefix) async {
    if (_stillCurrent) await _store.invalidatePrefix(prefix);
  }

  /// Eviction is by age and names no scope, so it is never fenced.
  @override
  Future<int> evictExpired() => _store.evictExpired();
}

/// The store one asynchronous read should work through: fenced when the
/// cache is scoped, itself otherwise — a store with no principal has no
/// principal to change under it.
CacheStore fenceRead(CacheStore cache) =>
    cache is ScopedCacheStore ? cache.fenced() : cache;

/// Which sign-in this is, counted (#1557).
///
/// A scope names a (backend, principal) pair, so A → signed out → A
/// resolves to the very same scope: a read started before the sweep
/// would compare equal and write its rows back into the cache the sweep
/// had just emptied. The generation is what tells two sessions of the
/// same person apart. `signOutAndForget` bumps it BEFORE the sweep, so
/// everything already in flight is stale by the time the files go.
///
/// It only counts up, and nothing reads the number but a fence comparing
/// it with its own.
class CacheSession {
  CacheSession();

  static final CacheSession instance = CacheSession();

  int _generation = 0;

  int get generation => _generation;

  /// Ends the current session as far as the cache is concerned: every
  /// fence opened before this call is now stale, whatever the scope
  /// resolves to afterwards.
  void invalidate() => _generation++;
}

@Riverpod(keepAlive: true)
CacheStore cacheStore(Ref ref) => ScopedCacheStore(
      FileCacheStore(),
      () => cacheScope(
        backendUrl:
            bootBackendUrl.isEmpty
                ? (compiledDefaultEndpoint ?? referenceEndpoint).url
                : bootBackendUrl,
        userId: ref.read(sessionSourceProvider).currentUserId,
      ),
    );
