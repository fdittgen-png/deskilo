// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the places' rental prices and the commands that set them and rent a place out.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/space_rentals.dart';
import '../data/supabase_space_rental_repository.dart';
import '../domain/space_rental.dart';
import 'credit_providers.dart';

final spaceRentalRepositoryProvider = Provider<SpaceRentalRepository>(
  (ref) => SupabaseSpaceRentalRepository(ref.watch(moneyClientProvider)),
);

/// Pricing and renting out places.
final spaceRentalsProvider = Provider<SpaceRentals>((ref) => SpaceRentals(ref.watch(spaceRentalRepositoryProvider)));

/// Every rental price of the business's offices and levels.
final spaceRentalFeesProvider = FutureProvider.autoDispose.family<List<SpaceRentalFee>, String>(
  (ref, workspaceId) => ref.watch(spaceRentalRepositoryProvider).fees(workspaceId),
  retry: (_, _) => null,
);
