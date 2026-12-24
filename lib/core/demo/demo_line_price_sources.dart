// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the configured prices of the open Demo space are read from: its own catalogue and deals, its stock's units, its
// day and the features it has on, each read when a price is asked for, so a change made in the Demo counts at once.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show myPermissionsProvider;

import '../features/enabled_feature_keys.dart';
import '../time/business_day.dart';
import '../time/clock.dart';
import 'data/demo_line_prices.dart';
import 'data/demo_money.dart';
import 'data/demo_unit_conversions.dart' show demoUnitPriceCents;
import 'data/quotes/demo_quotes_domain.dart';
import 'routing/demo_routing_features.dart';

/// The configured prices of the space whose store is [money], as [ref]'s scope has it open.
DemoLinePrices demoLinePrices(Ref ref, DemoMoney money) => _OpenSpaceReader(ref, _OpenSpacePrices(ref, money));

/// The open space's reader: it answers whom the server answers, and knows the variants of the space's stock.
class _OpenSpaceReader extends DemoLinePrices implements DemoVariantChoices {
  const _OpenSpaceReader(this._ref, super.sources);

  final Ref _ref;

  /// As the server: where neither quotes nor orders are on, the price is for whoever may issue the invoices, and only
  /// while invoices are written.
  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) {
    final keys = _ref.read(enabledFeatureKeysProvider);
    bool on(String key) => featureOn(keys, key, byDefault: false);
    // a scope that knows no features refuses nobody by them
    if (keys != null && !on('salesOrders') && !on('customerQuotes')) {
      if (!on('standaloneInvoicing')) throw const QuoteRefusal(QuoteRefusalKind.featureOff);
      if (!_ref.read(myPermissionsProvider).any((p) => p.wireName == 'issueInvoices')) {
        throw const QuoteRefusal(QuoteRefusalKind.notAllowed);
      }
    }
    return super.linePrice(workspaceId, question);
  }

  @override
  Future<List<int?>> variantPrices(String workspaceId, String itemId) async => [
    for (final v in await _ref.read(stockConfigCommandsProvider).variants(workspaceId, itemId))
      if (v.active && v.id != null) v.priceCents,
  ];
}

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
