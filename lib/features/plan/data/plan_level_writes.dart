// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan's levels written: created, placed on a site, renamed, booked as a
// whole, deleted (#587 through the owner-only RPC) and reordered as one command
// (#2010). Every write drops the cached plan after it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../../core/data/server_names.dart';
import '../domain/floor_plan_repository.dart';
import '../domain/floor_sites.dart';
import '../domain/level.dart';
import 'plan_rows.dart';
import 'plan_write_seam.dart';

mixin PlanLevelWrites on PlanWriteSeam {
  Future<Level> createLevel(
    String workspaceId,
    String name,
    int sortOrder,
  ) async {
    final row = await planClient
        .from(ServerTable.levels)
        .insert({
          'workspace_id': workspaceId,
          'name': name,
          'sort_order': sortOrder,
        })
        .select()
        .single();
    await bustPlanCache();
    return levelFromRow(row);
  }

  /// Moves a floor to a site; a server that is asked without a day means today.
  Future<void> setLevelSite(String levelId, String? siteId, {DateTime? from}) async {
    await planClient.rpc<dynamic>(
      'set_level_site',
      params: {'p_level_id': levelId, 'p_site_id': siteId, if (from != null) 'p_day': isoDay(from)},
    );
    await bustPlanCache(); // #2010 — else a warm cache shows the old site
  }

  /// Reads the sites the floors had. Not kept on the device: the days a move may count from change with the books.
  Future<FloorSites> fetchFloorSites(String workspaceId) async => FloorSites.fromJson(
    await planClient.rpc<Map<String, dynamic>>('level_sites_v1', params: {'p_workspace_id': workspaceId}),
  );

  Future<void> renameLevel(String levelId, String name) async {
    await planClient
        .from(ServerTable.levels)
        .update({'name': name})
        .eq('id', levelId);
    await bustPlanCache();
  }

  Future<void> setLevelBooking(
    String levelId, {
    required bool bookableAsWhole,
    required int priceCents,
  }) async {
    // Owner-only levels RLS (0003); the 0050 check keeps the price >= 0.
    await planClient
        .from(ServerTable.levels)
        .update({
          'bookable_as_whole': bookableAsWhole,
          'price_cents': priceCents,
        })
        .eq('id', levelId);
    await bustPlanCache();
  }

  Future<void> deleteLevel(String levelId) =>
      deletePlanObject('level', levelId);

  Future<LevelReorderOutcome> reorderLevels(
    String workspaceId,
    List<String> orderedLevelIds, {
    required List<String> expected,
  }) async {
    // #2010 — one atomic command (0320); the cache is busted whatever the
    // answer, since a conflict means it is old.
    final answer = await planClient.rpc<dynamic>(
      'reorder_levels',
      params: {
        'p_workspace_id': workspaceId,
        'p_level_ids': orderedLevelIds,
        'p_expected': expected,
      },
    );
    await bustPlanCache();
    return LevelReorderOutcome.fromJson(answer);
  }
}
