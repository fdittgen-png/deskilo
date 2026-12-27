// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/cache/cache_store.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/floor_site_commands.dart';
import '../data/supabase_floor_plan_repository.dart';
import '../domain/floor_plan.dart';
import '../domain/floor_plan_repository.dart';
import '../domain/level.dart';

part 'floor_plan_providers.g.dart';

/// #2564 O1 -- the client the plan feature's repositories run on: the
/// verified host of the selected workspace (never the root for a connected
/// one).
@Riverpod(keepAlive: true)
SupabaseClient planClient(Ref ref) =>
    ref.watch(selectedWorkspaceClientProvider);

@Riverpod(keepAlive: true)
FloorPlanRepository floorPlanRepository(Ref ref) =>
    SupabaseFloorPlanRepository(
      ref.watch(planClientProvider),
      ref.watch(cacheStoreProvider),
    );

/// Levels of the active workspace, sorted by sort_order.
@Riverpod(keepAlive: true)
Future<List<Level>> levels(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap: a bare
  // `ref.watch` on the far side of an await throws outright if the
  // provider was disposed while the future was in flight, and it is
  // a dependency registration in any case.
  final repository = ref.watch(floorPlanRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return repository.fetchLevels(workspaceId);
}

/// The sites the floors of the current business had, with the days a move may count from.
@riverpod
Future<FloorSites?> floorSites(Ref ref) async {
  final repository = ref.watch(floorPlanRepositoryProvider);
  // a floor that was written is read again with its days
  final levels = ref.watch(levelsProvider.future);
  final workspaceId = await currentWorkspaceId(ref);
  await levels;
  return workspaceId == null ? null : repository.fetchFloorSites(workspaceId);
}

/// The moves of the floors between the sites.
@riverpod
FloorSiteCommands floorSiteCommands(Ref ref) => FloorSiteCommands(ref.watch(floorPlanRepositoryProvider));

/// Everything drawn on one level. Family-keyed by level id.
@riverpod
Future<FloorPlan> floorPlan(Ref ref, String levelId) {
  return ref.watch(floorPlanRepositoryProvider).fetchPlan(levelId);
}

/// The level's decoded background image (0036), or null when none is set.
/// Fetched bytes are decoded once and cached; the plan and editor paint
/// it behind the grid. Failures degrade to null — the schematic still
/// renders, the photo is just absent.
// #1149 — kept alive and disposed, decoded once at a bounded width.
// AutoDispose meant every level-tab switch re-downloaded and re-decoded
// a full-resolution photo, and the `ui.Image` was never disposed — the
// plan, the reserve hub and the kiosk all paid it. 2048px is plenty for
// a plan behind a grid and bounds the decode's memory on a phone.
const int _maxBackgroundWidth = 2048;

@Riverpod(keepAlive: true)
Future<ui.Image?> levelBackground(Ref ref, String levelId) async {
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return null;
  final Uint8List? bytes = await ref
      .watch(floorPlanRepositoryProvider)
      .fetchLevelBackground(workspaceId, levelId);
  if (bytes == null || bytes.isEmpty) return null;
  final image = await _decodeBounded(bytes);
  ref.onDispose(image.dispose);
  return image;
}

Future<ui.Image> _decodeBounded(Uint8List bytes) async {
  final codec =
      await ui.instantiateImageCodec(bytes, targetWidth: _maxBackgroundWidth);
  final frame = await codec.getNextFrame();
  return frame.image;
}

/// A single plan illustration image decoded (0037), keyed by image id.
@Riverpod(keepAlive: true)
Future<ui.Image?> planImage(Ref ref, String imageId) async {
  final Uint8List? bytes =
      await ref.watch(floorPlanRepositoryProvider).fetchPlanImageBytes(imageId);
  if (bytes == null || bytes.isEmpty) return null;
  final image = await _decodeBounded(bytes);
  ref.onDispose(image.dispose);
  return image;
}

/// seat/office id → display name for the active workspace (labels in the
/// calendar and event feeds without loading every level's plan).
@Riverpod(keepAlive: true)
Future<Map<String, String>> targetNames(Ref ref) async {
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const {};
  return ref
      .watch(floorPlanRepositoryProvider)
      .fetchTargetNames(workspaceId);
}

/// seat/desk/office id → the id of its level, for the active workspace.
@Riverpod(keepAlive: true)
Future<Map<String, String>> targetLevels(Ref ref) async {
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const {};
  return ref
      .watch(floorPlanRepositoryProvider)
      .fetchTargetLevels(workspaceId);
}

/// #1273 — whether member surfaces name a level's only room by the level.
/// One read shared by the list, the day, the week, the scan sheet and the
/// canvas, so no two of them can disagree. A read, not a watch: callers
/// rebuild with the screen that watches the features.
bool namesSingleRoomsByLevel(WidgetRef ref) => ref
    .read(enabledFeaturesSyncProvider)
    .contains(WorkspaceFeature.singleRoomLevelNames);

/// The name of [levelId], or null before the levels have loaded.
String? levelNameOf(WidgetRef ref, String levelId) => ref
    .read(levelsProvider)
    .value
    ?.where((l) => l.id == levelId)
    .firstOrNull
    ?.name;
