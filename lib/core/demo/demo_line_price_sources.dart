// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the configured prices of the open Demo space are read from: its own catalogue and deals, its stock's units, its
// day and the features it has on, each read when a price is asked for, so a change made in the Demo counts at once.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../features/enabled_feature_keys.dart';
import '../time/business_day.dart';
import '../time/clock.dart';
import 'data/demo_line_prices.dart';
import 'data/demo_money.dart';
import 'data/demo_unit_conversions.dart' show demoUnitPriceCents;
import 'routing/demo_routing_features.dart';

/// The configured prices of the space whose store is [money], as [ref]'s scope has it open.
DemoLinePrices demoLinePrices(Ref ref, DemoMoney money) => DemoLinePrices(_OpenSpacePrices(ref, money));

class _OpenSpacePrices implements DemoPriceSources {
  const _OpenSpacePrices(this._ref, this._money);

  final Ref _ref;
  final DemoMoney _money;

  /// Whether the open space has the feature [key] on: one it was never asked about is off, as on the server.
  bool _on(String key) => featureOn(_ref.read(enabledFeatureKeysProvider), key, byDefault: false);

  @override
  String get currency => _ref.read(spaceCurrencyProvider) ?? '';

  @override
  DateTime get today => businessDateOf(_ref.read(clockProvider).now(), null);

  @override
  bool get negotiationsOn => _on('priceNegotiations');

  @override
  bool get promotionsOn => _on('promotions');

  @override
  DemoCataloguePrice? catalogue(String itemId) {
    final item = _money.services.where((s) => s.id == itemId).firstOrNull;
    if (item == null) return null;
    final promotion = item.promotion;
    return (listCents: item.priceCents, promoCents: promotion.runsOn(today) ? promotion.priceCents : null);
  }

  @override
  DemoDealPrice? dealOf(String memberId, String itemId) {
    final deal = _money.negotiations[memberId]?.active;
    return deal == null
        ? null
        : (validFrom: deal.validFrom, percent: deal.discountPercent, itemCents: deal.itemPrice('services', itemId));
  }

  @override
  Future<DemoSoldAs?> soldAs(String workspaceId, String itemId, {required String unit, String? variantId}) async {
    final stock = _ref.read(stockConfigCommandsProvider);
    final config = await stock.item(workspaceId, itemId);
    int? ownCents;
    if (variantId != null) {
      final variants = await stock.variants(workspaceId, itemId);
      final variant = variants.where((v) => v.id == variantId).firstOrNull;
      if (variant == null) return null;
      ownCents = variant.priceCents;
    }
    final conversions = await _ref.read(unitConversionsProvider).conversions(workspaceId);
    return (
      ownCents: ownCents,
      inUnit: (int cents, {required bool own}) => demoUnitPriceCents(config, unit, cents, conversions, own: own),
    );
  }
}
