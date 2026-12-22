// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the configured prices of the open Demo space are read from: its own catalogue and deals, its stock's units, its
// day and the features it has on, each read when a price is asked for, so a change made in the Demo counts at once.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../../features/money/domain/price_negotiation.dart';
import '../../features/money/domain/service_item.dart';
import '../../features/money/providers/business_day_provider.dart';
import '../../features/money/providers/credit_providers.dart' show spaceCurrencyProvider;
import '../../features/stock/domain/stock_config_commands.dart';
import '../../features/stock/domain/unit_conversions.dart';
import '../../features/stock/providers/stock_providers.dart' show stockConfigCommandsProvider;
import '../../features/stock/providers/workspace_units_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'data/demo_line_prices.dart';
import 'data/demo_money.dart';

/// The configured prices of the space whose store is [money], as [ref]'s scope has it open.
DemoLinePrices demoLinePrices(Ref ref, DemoMoney money) => DemoLinePrices(_OpenSpacePrices(ref, money));

class _OpenSpacePrices implements DemoPriceSources {
  const _OpenSpacePrices(this._ref, this._money);

  final Ref _ref;
  final DemoMoney _money;

  bool _on(WorkspaceFeature feature) => _ref.read(enabledFeaturesSyncProvider).contains(feature);

  @override
  String get currency => _ref.read(spaceCurrencyProvider) ?? '';

  @override
  DateTime get today => _ref.read(businessDayProvider);

  @override
  bool get negotiationsOn => _on(WorkspaceFeature.priceNegotiations);

  @override
  bool get promotionsOn => _on(WorkspaceFeature.promotions);

  @override
  List<ServiceItem> get services => _money.services;

  @override
  NegotiationDeal? dealOf(String memberId) => _money.negotiations[memberId]?.active;

  @override
  StockConfigCommands get stock => _ref.read(stockConfigCommandsProvider);

  @override
  Future<List<UnitConversion>> conversions(String workspaceId) =>
      _ref.read(unitConversionsProvider).conversions(workspaceId);
}
