// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- the deliveries of an invoice or a quote, and the delivery command.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_goods_delivery.dart';
import '../domain/goods_delivery.dart';
import 'credit_providers.dart';

/// The port and its types, for a Demo or a test that answers in its place.
export '../domain/goods_delivery.dart';

final goodsDeliveryPortProvider = Provider<GoodsDeliveryPort>(
  (ref) => SupabaseGoodsDelivery(ref.watch(moneyClientProvider)),
);

/// The place the goods of a delivery leave from: the one the business sells from, by its path. Null while it is not read,
/// or when its setting names no one place in use: the server then refuses the delivery and says so.
/// The composition root (lib/app) wires the business's setting and places behind it.
final goodsLeaveFromProvider = Provider.autoDispose<String?>((ref) => null);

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
