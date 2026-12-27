// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/guarded.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../data/supabase_unit_conversions.dart';
import '../data/supabase_workspace_units.dart';
import '../domain/unit_conversions.dart';
import '../domain/workspace_units.dart';

/// #4442 -- the units of measure of the selected business (the Demo keeps its own in memory).
final workspaceUnitsProvider = Provider<WorkspaceUnits>((ref) => SupabaseWorkspaceUnits(ref.watch(selectedWorkspaceClientProvider)));

/// #4442 -- the units of [workspaceId], archived ones included, for the screens and the pickers.
final workspaceUnitListProvider = FutureProvider.autoDispose.family<List<WorkspaceUnit>, String>(
  (ref, workspaceId) => ref.watch(workspaceUnitsProvider).units(workspaceId),
  retry: (_, _) => null,
  name: 'workspaceUnitListProvider',
);

/// #4442 -- the units a picker of what an item is counted in offers for [workspaceId]: the six of before while the feature is off,
/// every unit that is not archived when it is on. A business whose units cannot be read is offered the six of before (the picker
/// never waits on, or fails with, a read it can do without); [keep] is the unit the item already has.
Future<List<WorkspaceUnit>> pickableUnitsOf(WidgetRef ref, String workspaceId, {String? keep}) async {
  final on = ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.unitsOfMeasure);
  // the business's units are read whether the feature is on or not: it hides the screen that makes units, not the units that exist
  return guardRead(
    domain: 'stock',
    message: 'the units could not be read for a picker',
    read: () async => pickableUnits(await ref.read(workspaceUnitListProvider(workspaceId).future), unitsOn: on, keep: keep),
    fallback: (_) => pickableUnits(builtInUnits, unitsOn: false, keep: keep),
  );
}

/// #4479 -- the business's general unit conversions (1 kg = 1000 g), behind the port (the Demo keeps its own in memory).
final unitConversionsProvider = Provider<UnitConversions>((ref) => SupabaseUnitConversions(ref.watch(selectedWorkspaceClientProvider)));

/// #4479 -- the general conversions of [workspaceId], for the Settings screen.
final unitConversionListProvider = FutureProvider.autoDispose.family<List<UnitConversion>, String>(
  (ref, workspaceId) => ref.watch(unitConversionsProvider).conversions(workspaceId),
  retry: (_, _) => null,
  name: 'unitConversionListProvider',
);
