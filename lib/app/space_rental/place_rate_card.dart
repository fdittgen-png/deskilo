// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rate card of one place, opened from the form that rents it out: the same task the page of the rate cards opens, once
// the prices and the places are read.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/l10n/context_l10n.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/async_read_body.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'rate_card_access.dart';
import 'rate_card_task.dart';
import 'rentable_places.dart';

/// Gives the form that rents a place out the place's rate card, for whoever prices the places.
final Override openPlaceRateCardFromApp = openPlaceRateCardProvider.overrideWith(
  (ref) => pricesPlaces(ref.watch(enabledFeaturesSyncProvider).contains, ref.watch(myPermissionsProvider))
      ? PlaceRateCard.open
      : null,
);

/// The place's card once everything it shows is read.
@visibleForTesting
class PlaceRateCard extends ConsumerWidget {
  const PlaceRateCard({required this.workspaceId, required this.place, required this.currency, super.key});

  /// Opens the rate card of [place], its prices in [currency].
  static Future<void> open(
    BuildContext context,
    String workspaceId,
    RentalPlace place, {
    required String currency,
  }) => showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => PlaceRateCard(workspaceId: workspaceId, place: place, currency: currency),
  );

  final String workspaceId;
  final RentalPlace place;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // asked for together: watched one inside the other, each read would wait for the one before
    final readPlaces = ref.watch(rentablePlacesProvider);
    final readLines = ref.watch(spaceRentalLinesProvider(workspaceId));
    final readFallbacks = ref.watch(spaceRentalFallbacksProvider(workspaceId));
    return AsyncReadBody<List<RentablePlace>>.part(
      value: readPlaces,
      onRetry: () => ref.invalidate(rentablePlacesProvider),
      data: (places) => AsyncReadBody<List<PriceRuleLine>>.part(
        value: readLines,
        onRetry: () => ref.invalidate(spaceRentalLinesProvider(workspaceId)),
        data: (lines) => AsyncReadBody<Set<String>>.part(
          value: readFallbacks,
          onRetry: () => ref.invalidate(spaceRentalFallbacksProvider(workspaceId)),
          data: (fallbacks) {
            final card = places.where((p) => p.place == place).firstOrNull;
            // the place was taken off the plan while its rental was being filled in
            if (card == null) return Text(context.l10n.spaceRentalBadPlace);
            return rateCardOf(card, lines, fallbacks, const [], workspaceId: workspaceId, currency: currency);
          },
        ),
      ),
    );
  }
}
