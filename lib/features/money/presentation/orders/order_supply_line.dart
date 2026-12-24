// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One line of the card "Still needed": what is known of its goods, what already stands in purchase drafts, and the
// offers of the suppliers with what each costs and when it arrives against the first one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/order_supply.dart';
import '../../providers/purchase_draft_maker_provider.dart' show PurchaseDraftMade;
import '../widgets/purchase_labels.dart' show purchaseQuantityInUnit;

/// The list of the purchase orders, and the address one of them stands under.
const String purchaseOrdersAddress = '/money/purchase-orders';
const String purchaseOrderAddress = '$purchaseOrdersAddress/order';

/// The notice after drafts were [made]: their numbers, and how many lines still need a price.
String orderDraftsNotice(AppLocalizations l10n, List<PurchaseDraftMade> made) {
  final created = l10n.orderSupplyDraftsCreated(made.length, [for (final m in made) m.number].join(', '));
  final unpriced = made.fold(0, (sum, m) => sum + m.withoutPrice);
  return unpriced == 0 ? created : l10n.orderSupplyNoticeWith(created, l10n.stockReorderWithoutPrice(unpriced));
}

/// The unit that needs no word: a number alone is so many of the item.
const _piece = 'piece';

/// The one a sentence says in the singular; every other quantity, a part of one too, is a plural.
int _count(ExactQuantity q) => q == ExactQuantity.parse('1') ? 1 : 2;

/// What is known of [line] in one sentence; a part that is zero is left out.
String _knownSentence(AppLocalizations l10n, AppFormat format, OrderSupplyLine line) {
  final needed = format.shownQuantity(line.needed!);
  // pieces need no word; any other unit is said once, with the whole
  final left = line.unit == _piece || line.unit.isEmpty
      ? format.shownQuantity(line.left)
      : purchaseQuantityInUnit(l10n, format, line.left, line.unit);
  final stock = line.available!.isZero ? null : format.shownQuantity(line.available!);
  final way = line.onOrder!.isZero ? null : format.shownQuantity(line.onOrder!);
  final n = _count(line.onOrder!);
  final day = line.expectedOn == null ? null : format.calendarDay(line.expectedOn!);
  return switch ((stock, way, day)) {
    (null, null, _) => l10n.orderSupplyNeeded(needed, left),
    (final s?, null, _) => l10n.orderSupplyNeededStock(needed, left, s),
    (null, final w?, null) => l10n.orderSupplyNeededWay(n, needed, left, w),
    (null, final w?, final d?) => l10n.orderSupplyNeededWayDay(n, needed, left, w, d),
    (final s?, final w?, null) => l10n.orderSupplyNeededStockWay(n, needed, left, s, w),
    (final s?, final w?, final d?) => l10n.orderSupplyNeededStockWayDay(n, needed, left, s, w, d),
  };
}

/// When the goods of [offer] arrive, against the day they are wanted.
String _arrivalText(AppLocalizations l10n, AppFormat format, SupplyOffer offer) {
  if (offer.arrivesOn == null) return l10n.orderSupplyArrivalUnknown;
  final day = format.calendarDay(offer.arrivesOn!);
  return switch (offer.daysLate) {
    null => l10n.orderSupplyArrives(day),
    0 => l10n.orderSupplyArrivesOnTime(day),
    final late when late > 0 => l10n.orderSupplyArrivesLate(late, day),
    final early => l10n.orderSupplyArrivesEarly(-early, day),
  };
}

/// What [offer] costs and when it comes against the [first] one; null when nothing can be compared. Prices are compared
/// in one currency only.
String? _againstText(AppLocalizations l10n, AppFormat format, SupplyOffer offer, SupplyOffer first) {
  final price = offer.totalCents == null || first.totalCents == null || offer.currency != first.currency
      ? null
      : _priceAgainst(l10n, format, offer.totalCents! - first.totalCents!, offer.currency!);
  if (price == null) return null;
  final days = offer.arrivesOn == null || first.arrivesOn == null ? null : _daysBetween(first.arrivesOn!, offer.arrivesOn!);
  return switch (days) {
    null => price,
    0 => l10n.orderSupplyAgainstSameDay(price),
    final later when later > 0 => l10n.orderSupplyAgainstLater(later, price),
    final earlier => l10n.orderSupplyAgainstEarlier(-earlier, price),
  };
}

/// [difference] in minor units of [currency] as more, less or the same price.
String _priceAgainst(AppLocalizations l10n, AppFormat format, int difference, String currency) {
  if (difference == 0) return l10n.orderSupplySamePrice;
  final amount = format.moneyIn(currency).formatMinor(difference.abs());
  return difference > 0 ? l10n.orderSupplyMore(amount) : l10n.orderSupplyLess(amount);
}

/// The calendar days from [from] to [to], whatever the clock did in between.
int _daysBetween(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// The block of one [line] that lacks something or cannot be read.
class OrderSupplyLineBlock extends StatelessWidget {
  const OrderSupplyLineBlock({
    super.key,
    required this.text,
    required this.line,
    required this.format,
    required this.draftId,
    required this.mayBuy,
    required this.mayChangeItem,
    required this.chosen,
    required this.onChoose,
  });

  /// The line's number and text, as the order's lines write them.
  final String text;
  final OrderSupplyLine line;
  final AppFormat format;

  /// The one purchase draft that holds something of the order; null when several do.
  final String? draftId;

  /// Whether the person may buy: only they read offers and are led to a draft.
  final bool mayBuy;

  /// Whether the person may record a supplier at the item.
  final bool mayChangeItem;

  /// The offer that is chosen at the line.
  final SupplyOffer Function(OrderSupplyLine line, List<SupplyOffer> offers) chosen;

  /// Chooses an offer; null where no draft can be made, or while one is.
  final ValueChanged<SupplyOffer>? onChoose;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (text.isNotEmpty) Text(text),
        if (line.unread)
          Text(line.itemId == null ? l10n.orderSupplyNoItem : l10n.orderSupplyUnread)
        else ...[
          Text(_knownSentence(l10n, format, line)),
          if (!line.inDrafts!.isZero) ...[
            Text(l10n.orderSupplyInDrafts(_count(line.inDrafts!), format.shownQuantity(line.inDrafts!))),
            if (mayBuy)
              TextButton(
                key: ValueKey('order-supply-draft-${line.lineId}'),
                onPressed: () => switch (draftId) {
                  final id? => openRecordFrom(context, '$purchaseOrderAddress/$id'),
                  null => context.go(purchaseOrdersAddress),
                },
                child: Text(draftId == null ? l10n.orderSupplyOpenOrders : l10n.orderSupplyOpenDraft),
              ),
          ],
          if (line.offers case final offers? when mayBuy) ..._offers(context, offers),
        ],
      ],
    );
  }

  /// The [offers] to choose from; one alone is text, and none says that no supplier is recorded.
  List<Widget> _offers(BuildContext context, List<SupplyOffer> offers) {
    final l10n = context.l10n;
    if (offers.isEmpty) {
      return [
        Text(l10n.orderSupplyNoSupplier),
        if (mayChangeItem && line.itemId != null)
          TextButton(
            key: ValueKey('order-supply-item-${line.lineId}'),
            onPressed: () => openRecordFrom(context, '/stock/items/${line.itemId}'),
            child: Text(l10n.orderSupplyOpenItem),
          ),
      ];
    }
    if (offers.length == 1 || onChoose == null) {
      return [
        for (final o in offers)
          Padding(
            key: ValueKey('order-supply-offer-${o.mappingId}'),
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(o.supplierName), _facts(context, o, offers.first)],
            ),
          ),
      ];
    }
    return [
      RadioGroup<String>(
        key: ValueKey('order-supply-offers-${line.lineId}'),
        groupValue: chosen(line, offers).mappingId,
        onChanged: (id) => onChoose?.call(offers.firstWhere((o) => o.mappingId == id)),
        child: Column(
          children: [
            for (final o in offers)
              RadioRow<String>(
                key: ValueKey('order-supply-offer-${o.mappingId}'),
                value: o.mappingId,
                title: Text(o.supplierName),
                subtitle: _facts(context, o, offers.first),
              ),
          ],
        ),
      ),
    ];
  }

  /// What [offer] brings, what it costs, when it arrives, and how it stands against the [first] one.
  Widget _facts(BuildContext context, SupplyOffer offer, SupplyOffer first) {
    final l10n = context.l10n;
    final quantity = purchaseQuantityInUnit(l10n, format, offer.quantity, offer.purchaseUnit);
    final against = identical(offer, first) ? null : _againstText(l10n, format, offer, first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          offer.totalCents == null || offer.currency == null
              ? l10n.orderSupplyBuysUnpriced(quantity)
              : l10n.orderSupplyBuys(quantity, format.moneyIn(offer.currency!).formatMinor(offer.totalCents!)),
        ),
        Text(_arrivalText(l10n, format, offer)),
        if (against != null) Text(against),
      ],
    );
  }
}
