// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the places' rate cards, the quote of a rental, and the commands that set them and rent a place out.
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

/// Every rate-card line of the business's places.
final spaceRentalLinesProvider = FutureProvider.autoDispose.family<List<PriceRuleLine>, String>(
  (ref, workspaceId) => ref.watch(spaceRentalRepositoryProvider).lines(workspaceId),
  retry: (_, _) => null,
);

/// The places that take their parent's prices while they have none.
final spaceRentalFallbacksProvider = FutureProvider.autoDispose.family<Set<String>, String>(
  (ref, workspaceId) => ref.watch(spaceRentalRepositoryProvider).fallbacks(workspaceId),
  retry: (_, _) => null,
);

/// What a rental would cost, and by which line: the server's one quote.
typedef RentalQuoteAsk = ({String workspaceId, RentalPlace place, DateTime from, DateTime to, PriceUnit? unit});

final rentalQuoteProvider = FutureProvider.autoDispose.family<RentalQuote?, RentalQuoteAsk>(
  (ref, ask) => ref
      .watch(spaceRentalRepositoryProvider)
      .quote(ask.workspaceId, ask.place, ask.from, ask.to, unit: ask.unit),
  retry: (_, _) => null,
);
