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
    final officeContext =
        await fetchOfficeContext(deskRow['office_id'] as String);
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
  Future<FloorPlan> fetchPlan(String levelId) =>
      cachedFetch<FloorPlan>(
        cache: _cache,
        key: 'plan:$levelId',
        ttl: _ttl,
        mode: CacheReadMode.cacheFirst,
        // The raw four-table bundle is what gets cached; parsing always
        // runs with current code.
        fetchRaw: () => _fetchPlanRows(levelId),
        parse: (payload) => planFromRows(
          levelId,
          Map<String, dynamic>.from(payload as Map),
        ),
      );

  /// #2011 — a level's plan, complete: a row past the server's cap was a
  /// seat drawn as missing, or its booking as free capacity.
  ///
  /// #4822 — the images do not depend on the rooms, so they are read
  /// beside the room → desk → seat chain instead of after it: one round
  /// trip fewer before the plan shows.
  ///
  /// #5277 — each table read counts its first page, so a table that fits in
  /// one page is one round trip, not a page and the empty page after it.
  Future<Map<String, dynamic>> _fetchPlanRows(String levelId) async {
    final imagesRead = fetchAllPages(
      table: 'plan_images',
      build: () => _client
          .from(ServerTable.planImages)
          .select()
          .eq('level_id', levelId)
          .order('id', ascending: true),
      countFirstPage: true,
    );
    // Future.wait, not a record's `.wait`: a failure keeps its own type,
    // which the cache's read-failure classification depends on.
    final rows = await Future.wait<Map<String, Object>>([
      _fetchRoomRows(levelId),
      imagesRead.then((images) => {'images': images}),
    ]);
    return {...rows[0], ...rows[1]};
  }

  /// The rooms of [levelId], then their desks, then those desks' seats.
  Future<Map<String, Object>> _fetchRoomRows(String levelId) async {
    final officeRows = await fetchAllPages(
      table: 'offices',
      build: () => _client
          .from(ServerTable.offices)
          .select()
          .eq('level_id', levelId)
          .order('id', ascending: true),
      countFirstPage: true,
    );
    final officeIds =
        officeRows.map((row) => row['id'] as String).toList();

    var deskRows = const <Map<String, dynamic>>[];
    var seatRows = const <Map<String, dynamic>>[];
    if (officeIds.isNotEmpty) {
      deskRows = await fetchAllIn(
        table: 'desks',
        ids: officeIds,
        build: (chunk) => _client.from(ServerTable.desks).select().inFilter('office_id', chunk).order('id', ascending: true),
        countFirstPage: true,
      );
      final deskIds = deskRows.map((row) => row['id'] as String).toList();
      if (deskIds.isNotEmpty) {
        seatRows = await fetchAllIn(
          table: 'seats',
          ids: deskIds,
          build: (chunk) => _client.from(ServerTable.seats).select().inFilter('desk_id', chunk).order('id', ascending: true),
          countFirstPage: true,
        );
      }
    }
    return {
      'offices': officeRows,
      'desks': deskRows,
      'seats': seatRows,
    };
  }
}
