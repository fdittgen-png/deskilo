// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2568 — the rooms the space rents.
import 'package:flutter_riverpod/flutter_riverpod.dart';


import '../application/room_rental_commands.dart';
import '../data/supabase_room_rental_repository.dart';
import '../domain/room_rental.dart';
import 'credit_providers.dart';
import 'money_workspace_seam.dart' show WorkspaceFeature, enabledFeaturesSyncProvider;
import 'recorded_suppliers.dart';
import 'supplier_providers.dart' show shownWithSuppliers;

// #4690 -- the rooms rented in and the places rented out are read together by the Demo's overrides.
export 'space_rental_providers.dart' show spaceRentalRepositoryProvider;

final roomRentalRepositoryProvider = Provider<RoomRentalRepository>(
  (ref) => SupabaseRoomRentalRepository(ref.watch(moneyClientProvider)),
);

/// Saving a rental and marking a level external.
final roomRentalCommandProvider = Provider<RoomRentalCommands>(
  (ref) => RoomRentalCommands(ref.watch(roomRentalRepositoryProvider)),
);

/// The rentals, levels and rentable rooms of one workspace, with invented lessors while the app is filmed.
final roomRentalsProvider = FutureProvider.autoDispose
    .family<RoomRentalsOverview, String>(
      (ref, workspaceId) => shownWithSuppliers(
        ref,
        workspaceId,
        ref.watch(roomRentalRepositoryProvider).fetchOverview(workspaceId),
        (read, keys) => RoomRentalsOverview(
          rentals: [for (final r in read.rentals) recordingRoomRental(r, keys)],
          levels: read.levels,
          rooms: read.rooms,
        ),
      ),
      name: 'roomRentalsProvider',
    );

/// Whether a floor is rented from someone else; null while the business rents no rooms, or while that is not read.
final rentedFloorProvider = Provider.autoDispose.family<bool?, ({String workspaceId, String levelId})>(
  (ref, floor) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.externalRooms)
      ? ref.watch(roomRentalsProvider(floor.workspaceId)).value?.rentsFloor(floor.levelId)
      : null,
);

/// The plans a room can be opened to.
final roomPlansProvider = FutureProvider.autoDispose
    .family<List<RoomPlan>, String>(
      (ref, workspaceId) =>
          ref.watch(roomRentalRepositoryProvider).fetchPlans(workspaceId),
      name: 'roomPlansProvider',
    );
