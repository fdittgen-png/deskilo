// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form that rents a place out says beside its fields: the price of the length chosen, that the place has none and
// where to set it, or that the price could not be read; and after a rented floor's refusal, where to put it right.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../money/domain/purchase.dart' show purchaseManagePermission;
import '../../../money/domain/space_rental.dart';
import '../../../money/presentation/widgets/rented_rooms_sheet.dart';
import '../../../money/providers/space_rental_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';

/// What a quote is asked for: the place and the time, in the unit the length was chosen in.
typedef RentalQuoteAsk = ({String workspaceId, RentalPlace place, DateTime from, DateTime to, PriceUnit? unit});

/// The price of [ask], in the words of [charged]. A failed read is said as one, with Try again: only the server's own "no
/// line prices this length" is said as no price.
class RentalPriceLine extends ConsumerWidget {
  const RentalPriceLine({required this.ask, required this.currency, required this.charged, super.key});

  final RentalQuoteAsk ask;

  /// The business's currency, which a price set from here is in.
  final String currency;
  final String Function(RentalQuote quote) charged;

  /// Opens the place's prices, then asks for the price again: it may have one now.
  Future<void> _setPrice(BuildContext context, WidgetRef ref, OpenPlaceRateCard open) async {
    await open(context, ask.workspaceId, ask.place, currency: currency);
    if (context.mounted) ref.invalidate(rentalQuoteProvider(ask));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(openPlaceRateCardProvider);
    return AsyncReadBody<RentalQuote?>.part(
      value: ref.watch(rentalQuoteProvider(ask)),
      onRetry: () => ref.invalidate(rentalQuoteProvider(ask)),
      retryKey: const ValueKey('space-rent-out-quote-retry'),
      data: (quote) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            quote == null ? context.l10n.spaceRentalNoFee : charged(quote),
            key: const ValueKey('space-rent-out-quote'),
          ),
          if (quote == null && open != null)
            TextButton.icon(
              key: const ValueKey('space-rent-out-set-price'),
              icon: const Icon(Icons.sell_outlined),
              label: Text(context.l10n.spaceRentalSetPrice),
              onPressed: () => unawaited(_setPrice(context, ref, open)),
            ),
        ],
      ),
    );
  }
}

/// The two ways on after a room of a rented floor was refused for want of a lease: record it, or say the floor is the
/// business's own. Both are done in the rented rooms, where the floor's switch and the room's lease stand together; shown
/// only to someone who may change them.
class RentedFloorActions extends ConsumerWidget {
  const RentedFloorActions({required this.workspaceId, super.key});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final held = ref.watch(myPermissionsProvider);
    if (!managesRentedRooms(ref.watch(enabledFeaturesSyncProvider).contains, held)) return const SizedBox.shrink();
    final l10n = context.l10n;
    void open() => unawaited(
      showRentedRoomsSheet(
        context,
        workspaceId,
        canMatch: held.any((p) => p.wireName == purchaseManagePermission),
      ),
    );
    return Wrap(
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
    );
  }
}
