// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2568 — the rooms the space rents.
import 'package:flutter_riverpod/flutter_riverpod.dart';


import '../application/room_rental_commands.dart';
import '../data/supabase_room_rental_repository.dart';
import '../domain/room_rental.dart';
import 'credit_providers.dart';

// #4690 -- the rooms rented in and the places rented out are read together by the Demo's overrides.
export 'space_rental_providers.dart' show spaceRentalRepositoryProvider;

final roomRentalRepositoryProvider = Provider<RoomRentalRepository>(
  (ref) => SupabaseRoomRentalRepository(ref.watch(moneyClientProvider)),
);

/// Saving a rental and marking a level external.
final roomRentalCommandProvider = Provider<RoomRentalCommands>(
  (ref) => RoomRentalCommands(ref.watch(roomRentalRepositoryProvider)),
);

/// The rentals, levels and rentable rooms of one workspace.
final roomRentalsProvider = FutureProvider.autoDispose
    .family<RoomRentalsOverview, String>(
      (ref, workspaceId) =>
          ref.watch(roomRentalRepositoryProvider).fetchOverview(workspaceId),
    );

/// The plans a room can be opened to.
final roomPlansProvider = FutureProvider.autoDispose
    .family<List<RoomPlan>, String>(
      (ref, workspaceId) =>
          ref.watch(roomRentalRepositoryProvider).fetchPlans(workspaceId),
    );
