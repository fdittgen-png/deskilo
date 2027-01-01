// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the one press for order, delivery and invoice is offered on a page: what the document allows, set against what
// lies at the place goods leave from. While that is being read the
// press keeps its place and rests, so that it pushes no other button away when it comes; a refused read offers the single steps.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/all_at_once.dart';
import '../domain/customer_order.dart';
import '../domain/customer_quote.dart';
import 'business_day_provider.dart';
import 'goods_delivery_providers.dart';

/// What the one press would make, and the place its goods leave from.
typedef AllAtOnceOffer = ({AllAtOnce plan, String place});

/// What a page knows of the one press: the [offer], or that it is still [reading] whether there is one.
typedef AllAtOnceRead = ({AllAtOnceOffer? offer, bool reading});

const AllAtOnceRead _none = (offer: null, reading: false);
const AllAtOnceRead _reading = (offer: null, reading: true);

/// The buttons of a page that may offer the one press.
extension AllAtOncePlace on AllAtOnceRead {
  /// Whether the press takes its place among them: once it is offered, and while that is being read.
  bool get takesPlace => reading || offer != null;
}

/// The one press over [quote], watched by its page; without an offer the single steps stand alone.
AllAtOnceRead quoteAtOnce(WidgetRef ref, String workspaceId, CustomerQuote quote, {required bool deliveriesOn}) {
  if (!deliveriesOn || quote.status != QuoteStatus.accepted) return _none;
  final made = ref.watch(
    goodsDeliveriesProvider((workspaceId: workspaceId, source: GoodsDeliverySource.quote, sourceId: quote.id)),
  );
  final delivered = made.hasError || (made.value?.isNotEmpty ?? false);
  final read = _inStock(ref, allAtOnceOfQuote(quote, delivered: delivered, today: ref.watch(businessDayProvider)));
  return read.takesPlace && made.value == null ? _reading : read;
}

/// The one press over [order], watched by its page; without an offer the single steps stand alone.
AllAtOnceRead orderAtOnce(WidgetRef ref, CustomerOrder order, {required bool deliveriesOn}) =>
    deliveriesOn ? _inStock(ref, allAtOnceOfOrder(order, today: ref.watch(businessDayProvider))) : _none;

/// [plan] with the place its goods leave from, once the stock says that all of them lie there.
AllAtOnceRead _inStock(WidgetRef ref, AllAtOnce? plan) {
  final place = ref.watch(goodsLeaveFromProvider);
  if (plan == null) return _none;
  if (place == null) return ref.watch(goodsPlaceReadingProvider) ? _reading : _none;
  final stock = <PlaceStock>[];
  var reading = false;
  for (final item in plan.itemIds) {
    final read = ref.watch(goodsInStockProvider(item));
    if (read.hasError) return _none;
    final rows = read.value;
    if (rows == null && !read.isLoading) return _none;
    reading |= rows == null;
    stock.addAll(rows ?? const []);
  }
  if (reading) return _reading;
  return plan.coveredBy(stock) ? (offer: (plan: plan, place: place), reading: false) : _none;
}
