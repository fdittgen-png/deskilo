// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/cache/cache_store.dart';
import '../../../core/cache/cached_fetch.dart';
import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_names.dart';
import '../domain/floor_plan.dart';
import '../domain/floor_plan_repository.dart';
import '../domain/level.dart';
import '../domain/seat_context.dart';
import 'place_index.dart';
import 'plan_decor_writes.dart';
import 'plan_level_writes.dart';
import 'plan_media_writes.dart';
import 'plan_rows.dart';
import 'plan_space_writes.dart';
import 'plan_write_seam.dart';

/// The plan's server side: the reads here, cached (#2011 complete past the
/// server's row cap); the writes in one mixin per concern, each dropping the
/// cache after it.
class SupabaseFloorPlanRepository
    with
        PlanWriteSeam,
        PlanDecorWrites,
        PlanLevelWrites,
        PlanMediaWrites,
        PlanSpaceWrites
    implements FloorPlanRepository {
  SupabaseFloorPlanRepository(this._client, this._cache);

  final SupabaseClient _client;

  /// Tankstellen-style cache: fresh entries answer reads instantly,
  /// stale ones back the offline fallback, and every mutation in this
  /// repo busts the plan/levels prefixes so a fresh read is
  /// network-true.
  final CacheStore _cache;

  static const Duration _ttl = Duration(minutes: 10);

  /// Bust every cached read this repo serves. Prefix-coarse on purpose:
  /// delete-by-id mutations don't know their level, and correctness
  /// beats keeping a sibling floor's 10-minute entry warm.
  Future<void> _bust() async {
    await _cache.invalidatePrefix('levels:');
    await _cache.invalidatePrefix('plan:');
  }

  @override
  Future<void> invalidateCache() => _bust();

  @override
  SupabaseClient get planClient => _client;

  @override
  Future<void> bustPlanCache() => _bust();

  @override
  Future<List<Level>> fetchLevels(String workspaceId) =>
      cachedFetch<List<Level>>(
        cache: _cache,
        key: 'levels:$workspaceId',
        ttl: _ttl,
        mode: CacheReadMode.cacheFirst,
        // #2011 — read to the end whatever the server's row cap.
        fetchRaw: () => fetchAllPages(
          table: 'levels',
          build: () => _client
              .from(ServerTable.levels)
              .select()
              .eq('workspace_id', workspaceId)
              .order('sort_order', ascending: true)
              .order('id', ascending: true),
        ),
        // #572 — a PENDING member reads zero levels through RLS; caching
        // that emptiness made the workspace stay blank after approval
        // until the entry died. Emptiness is cheap to refetch and never
        // worth persisting.
        cacheable: (payload) => payload is List && payload.isNotEmpty,
        parse: (payload) => [
          for (final row in payload as List)
            levelFromRow(Map<String, dynamic>.from(row as Map)),
        ],
      );

  @override
  Future<Map<String, String>> fetchTargetNames(String workspaceId) =>
      fetchPlaceNames(_client, workspaceId);

  @override
  Future<Map<String, String>> fetchTargetLevels(String workspaceId) =>
      fetchPlaceLevels(_client, workspaceId);

  // #182: four small keyed reads along seats → desks → offices → levels
  // instead of one PostgREST FK-embedded select — the plain form is
  // obviously covered by the existing is_member_of RLS selects and needs
  // no assumptions about the embed syntax of the postgrest version.
  @override
  Future<SeatContext?> fetchSeatContext(String seatId) async {
    final seatRow = await _client
        .from(ServerTable.seats)
        .select('name, desk_id')
        .eq('id', seatId)
        .maybeSingle();
    if (seatRow == null) return null;
    final deskRow = await _client
        .from(ServerTable.desks)
        .select('name, office_id')
        .eq('id', seatRow['desk_id'] as String)
        .maybeSingle();
    if (deskRow == null) return null;
    final officeContext = await fetchOfficeContext(
      deskRow['office_id'] as String,
    );
    if (officeContext == null) return null;
    return SeatContext(
      levelId: officeContext.levelId,
      levelName: officeContext.levelName,
      officeName: officeContext.officeName,
      deskName: deskRow['name'] as String,
      seatName: seatRow['name'] as String,
    );
  }

  @override
  Future<SeatContext?> fetchOfficeContext(String officeId) async {
    final officeRow = await _client
        .from(ServerTable.offices)
        .select('name, level_id')
        .eq('id', officeId)
        .maybeSingle();
    if (officeRow == null) return null;
    final levelRow = await _client
        .from(ServerTable.levels)
        .select('id, name')
        .eq('id', officeRow['level_id'] as String)
        .maybeSingle();
    if (levelRow == null) return null;
    return SeatContext(
      levelId: levelRow['id'] as String,
      levelName: levelRow['name'] as String,
      officeName: officeRow['name'] as String,
    );
  }

  @override
  Future<FloorPlan> fetchPlan(String levelId) => cachedFetch<FloorPlan>(
    cache: _cache,
    key: 'plan:$levelId',
    ttl: _ttl,
    mode: CacheReadMode.cacheFirst,
    // The raw four-table bundle is what gets cached; parsing always
    // runs with current code.
    fetchRaw: () => _fetchPlanRows(levelId),
    parse: (payload) =>
        planFromRows(levelId, Map<String, dynamic>.from(payload as Map)),
  );

  /// #2011 — a level's plan, complete: a row past the server's cap was a
  /// seat drawn as missing, or its booking as free capacity.
  ///
  /// Reads the level's rooms, desks, seats and images, all four at the same
  /// time, and returns them as the bundle [planFromRows] parses and the cache
  /// keeps. Each table filters by the level itself, so no read waits for an
  /// earlier one's answer: the plan is one round trip deep, not three. Each
  /// read counts its first page, so a table that fits in one page is one
  /// round trip, not a page and the empty page after it.
  ///
  /// Refuses as a whole: if any of the four reads fails, the bundle fails
  /// with that read's error and no partial plan is returned or cached.
  Future<Map<String, dynamic>> _fetchPlanRows(String levelId) async {
    // Future.wait, not a record's `.wait`: a failure keeps its own type,
    // which the cache's read-failure classification depends on. It also
    // handles every read's error, so a second failure among reads already
    // in flight never surfaces as an unhandled async error.
    final rows = await Future.wait<List<Map<String, dynamic>>>([
      _levelRows(
        ServerTable.offices,
        () => _client.from(ServerTable.offices).select(),
        levelFilter: 'level_id',
        levelId: levelId,
      ),
      // A desk carries no level: the inner embed of its room filters it by
      // the room's level on the server, instead of by room ids the client
      // would first have to read.
      _levelRows(
        ServerTable.desks,
        () => _client
            .from(ServerTable.desks)
            .select('*, ${ServerTable.offices}!inner(level_id)'),
        levelFilter: '${ServerTable.offices}.level_id',
        levelId: levelId,
        embedded: ServerTable.offices,
      ),
      // A seat reaches its level through its desk and that desk's room.
      _levelRows(
        ServerTable.seats,
        () => _client
            .from(ServerTable.seats)
            .select(
              '*, ${ServerTable.desks}!inner(${ServerTable.offices}!inner(level_id))',
            ),
        levelFilter: '${ServerTable.desks}.${ServerTable.offices}.level_id',
        levelId: levelId,
        embedded: ServerTable.desks,
      ),
      _levelRows(
        ServerTable.planImages,
        () => _client.from(ServerTable.planImages).select(),
        levelFilter: 'level_id',
        levelId: levelId,
      ),
    ]);
    return {
      'offices': rows[0],
      'desks': rows[1],
      'seats': rows[2],
      'images': rows[3],
    };
  }

  /// Every row of [table] on [levelId], read to the end whatever the
  /// server's row cap and ordered by id so the pages never overlap.
  ///
  /// [select] starts the query, [levelFilter] is the column (or embedded
  /// path) that equals the level. [embedded] names the joined resource that
  /// only served the filter: it is removed from each row, so the cached
  /// bundle holds the table's own columns exactly as a plain select does.
  Future<List<Map<String, dynamic>>> _levelRows(
    String table,
    PostgrestFilterBuilder<PostgrestList> Function() select, {
    required String levelFilter,
    required String levelId,
    String? embedded,
  }) async {
    final rows = await fetchAllPages(
      table: table,
      build: () =>
          select().eq(levelFilter, levelId).order('id', ascending: true),
      countFirstPage: true,
    );
    if (embedded != null) {
      for (final row in rows) {
        row.remove(embedded);
      }
    }
    return rows;
  }
}
