// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/workspace_providers.dart';
import '../domain/floor_sites.dart';
import 'floor_plan_providers.dart';

/// The sites the floors of the current business had, with the days a move may count from.
final floorSitesProvider = FutureProvider.autoDispose<FloorSites?>((ref) async {
  final repository = ref.watch(floorPlanRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  return workspaceId == null ? null : repository.fetchFloorSites(workspaceId);
});
