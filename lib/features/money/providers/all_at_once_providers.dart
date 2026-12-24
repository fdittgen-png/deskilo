// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the one press for order, delivery and invoice is offered on a page: what the document allows, set against what
// lies at the place goods leave from. Anything that is not read yet, or was refused, offers the single steps.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/all_at_once.dart';
import '../domain/customer_order.dart';
import '../domain/customer_quote.dart';
import 'business_day_provider.dart';
import 'goods_delivery_providers.dart';

/// What the one press would make, and the place its goods leave from.
typedef AllAtOnceOffer = ({AllAtOnce plan, String place});

/// The one press over [quote], watched by its page; null when the single steps are offered.
AllAtOnceOffer? quoteAtOnce(WidgetRef ref, String workspaceId, CustomerQuote quote, {required bool deliveriesOn}) {
  if (!deliveriesOn || quote.status != QuoteStatus.accepted) return null;
  final made = ref.watch(
    goodsDeliveriesProvider((workspaceId: workspaceId, source: GoodsDeliverySource.quote, sourceId: quote.id)),
  );
  final delivered = made.hasError || (made.value?.isNotEmpty ?? true);
  return _inStock(ref, allAtOnceOfQuote(quote, delivered: delivered, today: ref.watch(businessDayProvider)));
}

/// The one press over [order], watched by its page; null when the single steps are offered.
AllAtOnceOffer? orderAtOnce(WidgetRef ref, CustomerOrder order, {required bool deliveriesOn}) =>
    deliveriesOn ? _inStock(ref, allAtOnceOfOrder(order, today: ref.watch(businessDayProvider))) : null;

/// [plan] with the place its goods leave from, once the stock says that all of them lie there.
AllAtOnceOffer? _inStock(WidgetRef ref, AllAtOnce? plan) {
  final place = ref.watch(goodsLeaveFromProvider);
  if (plan == null || place == null) return null;
  final stock = <PlaceStock>[];
  for (final item in plan.itemIds) {
    final read = ref.watch(goodsInStockProvider(item));
    final rows = read.hasError ? null : read.value;
    if (rows == null) return null;
    stock.addAll(rows);
  }
  return plan.coveredBy(stock) ? (plan: plan, place: place) : null;
}
