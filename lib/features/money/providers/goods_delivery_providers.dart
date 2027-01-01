// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- the deliveries of an invoice or a quote, and the delivery command.
import 'package:flutter/widgets.dart' show BuildContext, ValueChanged, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_goods_delivery.dart';
import '../domain/all_at_once.dart' show PlaceStock;
import '../domain/delivery_facts.dart';
import '../domain/delivery_picks.dart' show ScannedGoods;
import '../domain/goods_delivery.dart';
import 'credit_providers.dart';

/// The port and its types, for a Demo or a test that answers in its place.
export '../domain/delivery_facts.dart';
export '../domain/delivery_picks.dart';
export '../domain/goods_delivery.dart';

final goodsDeliveryPortProvider = Provider<GoodsDeliveryPort>(
  (ref) => SupabaseGoodsDelivery(ref.watch(moneyClientProvider)),
);

/// The place the goods of a delivery leave from: the one the business sells from, by its path. Null while it is not read,
/// or when its setting names no one place in use: the server then refuses the delivery and says so.
/// The composition root (lib/app) wires the business's setting and places behind it.
final goodsLeaveFromProvider = Provider.autoDispose<String?>((ref) => null);

/// Whether that place is still being read, and is null for that alone. The composition root (lib/app) wires it.
final goodsPlaceReadingProvider = Provider.autoDispose<bool>((ref) => false);

/// What lies of the item asked for at that place, a row per lot and variant. Null while the place is not known; a person who
/// may not see the stock gets the server's refusal. Either way nobody is told that there is enough.
/// The composition root (lib/app) wires the stock's own figures behind it.
final goodsInStockProvider = FutureProvider.autoDispose.family<List<PlaceStock>?, String>(
  (ref, itemId) async => null,
  retry: (_, _) => null,
  name: 'goodsInStockProvider',
);

/// What a delivery of one document needs to know (the days, the places, the tracked lines, what left); read again when a
/// delivery is made.
final goodsDeliveryFactsProvider = FutureProvider.autoDispose
    .family<DeliveryFacts, ({String workspaceId, GoodsDeliverySource source, String sourceId})>(
      (ref, key) => ref.watch(goodsDeliveryPortProvider).facts(key.workspaceId, key.source, key.sourceId),
      retry: (_, _) => null,
      name: 'goodsDeliveryFactsProvider',
    );

/// Draws where lots and pieces are scanned for a delivery and tells [onGoods] what each code names. The composition root (lib/app) wires the stock's own scan bar, field and camera behind it; null where the
/// business keeps no stock.
typedef DeliveryScanner = Widget Function(ValueChanged<ScannedGoods> onGoods, {String? error});
final deliveryScannerProvider = Provider.autoDispose<DeliveryScanner?>((ref) => null);

/// Prints a label for each unit of a delivery: the item's name with the customer's code. The composition root (lib/app)
/// wires the shop's own label sizes and printers behind it; no right to see the stock is needed for it.
typedef UnitLabelPrinter = Future<void> Function(BuildContext context, List<({String name, String code})> units);
final unitLabelPrinterProvider = Provider<UnitLabelPrinter?>((ref) => null);

/// Whether the person may read what a scanned code names, which takes the right to see the stock. The composition root
/// (lib/app) wires that right behind it.
final deliveryCodesReadableProvider = Provider.autoDispose<bool>((ref) => true);

/// The deliveries of one document, oldest first; read again when a delivery is made. A refusal stays an error the
/// section words, never "nothing delivered".
final goodsDeliveriesProvider = FutureProvider.autoDispose
    .family<
      List<GoodsDelivery>,
      ({String workspaceId, GoodsDeliverySource source, String sourceId})
    >(
      (ref, key) => ref
          .watch(goodsDeliveryPortProvider)
          .deliveries(key.workspaceId, key.source, key.sourceId),
      retry: (_, _) => null,
      name: 'goodsDeliveriesProvider',
    );
