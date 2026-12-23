// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places the stock offers for the goods of a credit note (the seam of
// money/presentation/invoicing/credit_goods_places_seam.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/presentation/invoicing/credit_goods_places_seam.dart';
import '../providers/stock_providers.dart';
import 'stock_place_text.dart';

/// The business's own active places; the system's places (a supplier, a
/// customer, the road) take no goods back.
class StockCreditGoodsPlaces implements CreditGoodsPlaces {
  const StockCreditGoodsPlaces();

  @override
  AsyncValue<List<CreditGoodsPlace>> watch(WidgetRef ref, String workspaceId) {
    final separator = ref.watch(stockAddressSeparatorProvider);
    return ref.watch(stockPlaceConfigsProvider(workspaceId)).whenData(
      (places) => [
        for (final p in places)
          if (p.active && p.isAddressable) (id: p.id, name: stockPlaceTitle(p, separator)),
      ],
    );
  }

  @override
  void readAgain(WidgetRef ref, String workspaceId) =>
      ref.invalidate(stockPlaceConfigsProvider(workspaceId));
}
