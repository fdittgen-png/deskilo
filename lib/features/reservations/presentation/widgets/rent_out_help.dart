// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form that rents a place out says beside its fields: the price with its VAT, that a place has none and where to
// set it, or that the price could not be read; what each floor of a site costs; and after a rented floor's refusal, where to
// put it right.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../money/domain/rental_price.dart';
import '../../../money/domain/space_rental.dart';
import '../../../money/presentation/rental/rental_words.dart';
import '../../../money/providers/space_rental_providers.dart';

/// The price of [ask] in one line, VAT inside. A failed read is said as one, with Try again: only the server's own "no line
/// prices this length" is said as no price.
class RentalPriceLine extends ConsumerWidget {
  const RentalPriceLine({required this.ask, required this.currency, this.floors, super.key});

  final RentalPriceAsk ask;

  /// The business's currency, which a price set from here is in.
  final String currency;

  /// The names of the floors of a whole site, by their id; null for a single place.
  final Map<String, String>? floors;

  /// Opens the prices of [place], then asks for the price again: it may have one now.
  Future<void> _setPrice(BuildContext context, WidgetRef ref, OpenPlaceRateCard open, RentalPlace place) async {
    await open(context, ask.workspaceId, place, currency: currency);
    if (context.mounted) readRentalPriceAgain(ref, ask);
  }

  /// "2 × hour · €24.00 = €48.00 incl. VAT 20% (net €40.00)"; without its VAT where the business charges none.
  String _words(BuildContext context, RentalPrice price) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(currency);
    final line = floors == null
        ? rentalQuoteLine(l10n, money, price.quotes.single.quote!)
        : l10n.spaceRentalWholeSite;
    final amount = money.formatMinor(price.amountMinor);
    return price.vatPercent == 0
        ? l10n.spaceRentalAmount(line, amount)
        : l10n.spaceRentalAmountVat(
            line,
            amount,
            format.ratePercent(price.vatPercent),
            money.formatMinor(price.netMinor),
          );
  }

  /// That [place] has no price, by its floor's name in a whole site.
  String _noPrice(AppLocalizations l10n, RentalPlace place) => switch (floors?[place.id]) {
    final floor? => l10n.spaceRentalFloorNoPrice(floor),
    null => l10n.spaceRentalNoFee,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final open = ref.watch(openPlaceRateCardProvider);
    return AsyncReadBody<RentalPrice>.part(
      value: ref.watch(rentalPriceProvider(ask)),
      onRetry: () => readRentalPriceAgain(ref, ask),
      retryKey: const ValueKey('space-rent-out-quote-retry'),
      data: (price) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (price.unpriced.isEmpty) ...[
            Text(
              _words(context, price),
              key: const ValueKey('space-rent-out-quote'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (floors == null && price.quotes.single.quote!.owner.id != ask.places.single.id)
              Text(l10n.spaceRentalPricesOfParent, style: Theme.of(context).textTheme.bodySmall),
          ],
          for (final place in price.unpriced) ...[
            Text(_noPrice(l10n, place), key: ValueKey('space-rent-out-no-price-${place.id}')),
            if (open != null)
              TextButton.icon(
                key: ValueKey(floors == null ? 'space-rent-out-set-price' : 'space-rent-out-set-price-${place.id}'),
                icon: const Icon(Icons.sell_outlined),
                label: Text(l10n.spaceRentalSetPrice),
                onPressed: () => unawaited(_setPrice(context, ref, open, place)),
              ),
          ],
        ],
      ),
    );
  }
}

/// What each floor of a whole site costs, by its name in [floors]; nothing until the price is known: the line above the
/// buttons says why it is not.
class RentalFloorPrices extends ConsumerWidget {
  const RentalFloorPrices({required this.ask, required this.currency, required this.floors, super.key});

  final RentalPriceAsk ask;
  final String currency;
  final Map<String, String> floors;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(rentalPriceProvider(ask))) {
    AsyncValue(:final value?) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final q in value.quotes)
          if (q.quote case final quote?)
            Text(
              context.l10n.labelWithValue(
                floors[q.place.id] ?? '',
                appFormatOf(context).moneyIn(currency).formatMinor(quote.amountMinor),
              ),
              key: ValueKey('space-rent-out-floor-${q.place.id}'),
            ),
      ],
    ),
    _ => const SizedBox.shrink(),
  };
}

/// The two ways on after a room of a rented floor was refused for want of a lease: record it, or say the floor is the
/// business's own. Both are done in the rented rooms, where the floor's switch and the room's lease stand together; shown
/// only to someone who may change them.
class RentedFloorActions extends ConsumerWidget {
  const RentedFloorActions({required this.workspaceId, super.key});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final way = ref.watch(openRentedRoomsProvider);
    if (way == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    void open() => unawaited(way(context, workspaceId));
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          OutlinedButton(
            key: const ValueKey('space-rent-out-record-lease'),
            onPressed: open,
            child: Text(l10n.spaceRentalRecordLease),
          ),
          OutlinedButton(
            key: const ValueKey('space-rent-out-own-floor'),
            onPressed: open,
            child: Text(l10n.spaceRentalOwnFloor),
          ),
        ],
      ),
    );
  }
}
