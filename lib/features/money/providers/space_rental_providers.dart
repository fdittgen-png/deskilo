// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the places' rate cards, the quote of a rental, and the commands that set them and rent a place out.
import 'package:flutter/widgets.dart' show BuildContext;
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

/// Opens the rental prices of a place, in the business's currency.
typedef OpenPlaceRateCard =
    Future<void> Function(BuildContext context, String workspaceId, RentalPlace place, {required String currency});

/// How a place's rental prices are opened: the rate cards' own task, which the app puts here for whoever prices the places.
/// Null for everyone else, who is then offered no way to it.
final openPlaceRateCardProvider = Provider<OpenPlaceRateCard?>((ref) => null);

/// How the rented rooms are opened, where a floor is marked as rented or own and a room's lease is recorded: the app puts it
/// here for whoever manages them. Null for everyone else, who is then offered no way there.
final openRentedRoomsProvider = Provider<Future<void> Function(BuildContext context, String workspaceId)?>((ref) => null);

/// What a rental would cost, and by which line: the server's one quote.
final rentalQuoteProvider = FutureProvider.autoDispose
    .family<RentalQuote?, ({String workspaceId, RentalPlace place, DateTime from, DateTime to, PriceUnit? unit})>(
  (ref, ask) => ref
      .watch(spaceRentalRepositoryProvider)
      .quote(ask.workspaceId, ask.place, ask.from, ask.to, unit: ask.unit),
  retry: (_, _) => null,
);
