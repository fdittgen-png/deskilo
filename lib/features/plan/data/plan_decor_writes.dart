// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3074 — the server side of the plan's drawn symbols: a symbol is a
// `plan_images` row with a `kind` and no storage object (0607), so it
// follows the photos' rect, RLS and cleanup unchanged.
import '../../../core/data/server_names.dart';
import '../../../core/ids/request_id.dart';
import '../domain/grid_geometry.dart';
import '../domain/plan_image.dart';
import 'plan_rows.dart';
import 'plan_write_seam.dart';

mixin PlanDecorWrites on PlanWriteSeam {
  Future<PlanImage> createPlanDecor({
    required String workspaceId,
    required String levelId,
    required GridRect rect,
    required PlanDecorKind kind,
    String? imageId,
  }) async {
    final id = imageId ?? newRequestId();
    await planClient.from(ServerTable.planImages).upsert(
      {
        'id': id,
        'workspace_id': workspaceId,
        'level_id': levelId,
        'x': rect.x,
        'y': rect.y,
        'w': rect.w,
        'h': rect.h,
        'kind': kind.name,
      },
      onConflict: 'id',
      ignoreDuplicates: true,
    );
    await bustPlanCache();
    final row =
        await planClient.from(ServerTable.planImages).select().eq('id', id).single();
    return planImageFromRow(row);
  }

  Future<void> setPlanDecorTurns(String imageId, int quarterTurns) async {
    await planClient
        .from(ServerTable.planImages)
        .update({'quarter_turns': quarterTurns})
        .eq('id', imageId);
    await bustPlanCache();
  }
}
