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
import 'plan_rows_together.dart';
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

  /// Floors asked for at the same moment are read in one go.
  late final _together = PlanRowsTogether(_client);

  /// Tankstellen-style cache: fresh entries answer reads instantly,
  /// stale ones back the offline fallback, and every mutation in this
  /// repo busts the plan/levels prefixes so a fresh read is
  /// network-true.
  final CacheStore _cache;

  static const Duration _ttl = Duration(minutes: 10);

  /// Drops the copies [cache] has of the floors and plans of the business [workspaceId], and of no other. A plan is kept
  /// under its floor alone, so the copy of the floors says which they are; one whose floors are no longer kept has
  /// minutes to live.
  static Future<void> forgetCopies(CacheStore cache, String workspaceId) async {
    final floors = (await cache.get('levels:$workspaceId'))?.payload;
    if (floors is List) {
      for (final floor in floors) {
        if (floor case {'id': final String id}) await cache.invalidatePrefix('plan:$id');
      }
    }
    await cache.invalidatePrefix('levels:$workspaceId');
  }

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
    fetchRaw: () => _together.of(levelId),
    parse: (payload) =>
        planFromRows(levelId, Map<String, dynamic>.from(payload as Map)),
  );
}
