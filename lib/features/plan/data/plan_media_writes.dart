// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan's media written: a level's background and the photos placed on the
// plan. #2012 — an object is uploaded before the row that points at it, the
// reference goes before the object it named, and every write ends with the
// bounded sweep of orphaned objects.
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/media_reference_steps.dart';
import '../../../core/data/server_names.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/grid_geometry.dart';
import '../domain/plan_image.dart';
import 'plan_media_sweep.dart';
import 'plan_rows.dart';
import 'plan_write_seam.dart';

mixin PlanMediaWrites on PlanWriteSeam {
  StorageFileApi get _bucket =>
      planClient.storage.from(ServerBucket.floorPlans);

  Future<String?> _backgroundPath(String levelId) async =>
      (await planClient
              .from(ServerTable.levels)
              .select('background_path')
              .eq('id', levelId)
              .maybeSingle())?['background_path']
          as String?;

  Future<String?> _imagePath(String imageId) async =>
      (await planClient
              .from(ServerTable.planImages)
              .select('storage_path')
              .eq('id', imageId)
              .maybeSingle())?['storage_path']
          as String?;

  /// #2012 B — after a plan-media write, the bounded orphan cleanup.
  Future<void> _sweep(String workspaceId) => sweepPlanMediaOrphans(
    list: () async => [
      for (final p in await planClient.rpc<List<dynamic>>(
        'plan_media_orphans',
        params: {'p_workspace_id': workspaceId},
      ))
        p as String,
    ],
    remove: _bucket.remove,
  );

  MediaReferenceSteps _background({
    required String levelId,
    Uint8List? bytes,
    String? contentType,
  }) => MediaReferenceSteps(
    upload: (path) => _bucket.uploadBinary(
      path,
      bytes!,
      fileOptions: FileOptions(contentType: contentType),
    ),
    publish: (path) => planClient
        .from(ServerTable.levels)
        .update({'background_path': path})
        .eq('id', levelId),
    remove: (path) => _bucket.remove([path]),
  );

  Future<void> setLevelBackground(
    String workspaceId,
    String levelId, {
    required Uint8List bytes,
    required String contentType,
  }) async {
    // #2012 — a new object per upload; the old one stays live until the level
    // points at the new one (see MediaReferenceSteps).
    await _background(
      levelId: levelId,
      bytes: bytes,
      contentType: contentType,
    ).replace(
      candidate: '$workspaceId/$levelId.${newRequestId()}',
      previous: await _backgroundPath(levelId),
    );
    await bustPlanCache();
    await _sweep(workspaceId);
  }

  Future<void> clearLevelBackground(String workspaceId, String levelId) async {
    // #2012 — the reference first, then the object.
    await _background(levelId: levelId)
        .clear(previous: await _backgroundPath(levelId));
    await bustPlanCache();
    await _sweep(workspaceId);
  }

  Future<Uint8List?> fetchLevelBackground(
    String workspaceId,
    String levelId,
  ) async {
    final path = await _backgroundPath(levelId);
    if (path == null) return null;
    return _bucket.download(path);
  }

  Future<PlanImage> createPlanImage({
    required String workspaceId,
    required String levelId,
    required GridRect rect,
    required Uint8List bytes,
    required String contentType,
    String? imageId,
  }) async {
    // #2012 — the object first, then the row that points at it: no pending row
    // ever exists. The id is the operation's, so a retry re-uploads the same
    // path and the insert converges on one row; a lost insert answer leaves at
    // worst an unreferenced object.
    final id = imageId ?? newRequestId();
    await MediaReferenceSteps(
      upload: (path) => _bucket.uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: contentType, upsert: true),
      ),
      publish: (path) => planClient
          .from(ServerTable.planImages)
          .upsert(
            {
              'id': id,
              'workspace_id': workspaceId,
              'level_id': levelId,
              'x': rect.x,
              'y': rect.y,
              'w': rect.w,
              'h': rect.h,
              'storage_path': path!,
            },
            onConflict: 'id',
            ignoreDuplicates: true,
          ),
      remove: (path) => _bucket.remove([path]),
    ).replace(candidate: '$workspaceId/img/$id');
    await bustPlanCache();
    await _sweep(workspaceId);
    // Read back: the row a first attempt committed is the answer.
    final row = await planClient
        .from(ServerTable.planImages)
        .select()
        .eq('id', id)
        .single();
    return planImageFromRow(row);
  }

  Future<void> updatePlanImageRect(String imageId, GridRect rect) async {
    await planClient
        .from(ServerTable.planImages)
        .update({'x': rect.x, 'y': rect.y, 'w': rect.w, 'h': rect.h})
        .eq('id', imageId);
    await bustPlanCache();
  }

  Future<void> deletePlanImage(String imageId) async {
    final path = await _imagePath(imageId);
    // #2012 — the row first (no reference to a removed object), then the
    // object, best effort.
    await planClient.from(ServerTable.planImages).delete().eq('id', imageId);
    if (path != null && path != 'pending') {
      try {
        await _bucket.remove([path]);
      } on Object catch (e, st) {
        TraceLogger.instance.warn(
          'plan',
          'plan image object left for cleanup',
          error: e,
          stackTrace: st,
        );
      }
    }
    await bustPlanCache();
  }

  Future<Uint8List?> fetchPlanImageBytes(String imageId) async {
    final path = await _imagePath(imageId);
    if (path == null || path == 'pending') return null;
    return _bucket.download(path);
  }
}
