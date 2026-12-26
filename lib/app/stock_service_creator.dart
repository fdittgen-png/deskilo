// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The services of the business behind the stock's `StockServiceCreator` port: an item is made and changed as a
// service by the money feature's own commands, and the stock never imports them (this is the composition root, as for
// the purchase orders' stock actions).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRegime, vatRegimeFromWire, vatSplit;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/money/application/save_service.dart';
import '../features/money/domain/service_item.dart';
import '../features/money/domain/service_saved_values.dart';
import '../features/money/providers/money_providers.dart';
import '../features/stock/domain/stock_service_creator.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The services of an item of the stock, through the business's money repository.
class MoneyStockServiceCreator implements StockServiceCreator {
  const MoneyStockServiceCreator(this._ref);

  final Ref _ref;

  @override
  Future<List<StockVatChoice>> vatChoices(String workspaceId, {String? keep}) async {
    final rates = await _ref.read(vatRatesProvider.future);
    final offered = [for (final r in rates) if (r.id.isNotEmpty && (r.active || r.id == keep)) r]..sort((a, b) => a.isDefault == b.isDefault ? 0 : (a.isDefault ? -1 : 1));
    return [for (final r in offered) (id: r.id, label: r.label, percent: r.percent)];
  }

  @override
  Future<bool> chargesVat(String workspaceId) async {
    final workspace = await _ref.read(currentWorkspaceProvider.future);
    return workspace != null && vatRegimeFromWire(workspace.vatRegime) == VatRegime.vatRegistered;
  }

  @override
  int beforeVat(int grossCents, double percent) => vatSplit(grossCents, percent).netCents;

  @override
  Future<String?> lastItemRate(String workspaceId) async {
    ServiceItem? last;
    for (final s in await _ref.read(allServicesProvider.future)) {
      final made = s.system.createdAt;
      if (!s.stockable || made == null) continue;
      if (last == null || made.isAfter(last.system.createdAt!)) last = s;
    }
    final rate = last?.vatRateId ?? '';
    return rate.isEmpty ? null : rate;
  }

  @override
  Future<StockServiceFacts?> facts(String itemId) async {
    final service = await _service(itemId);
    if (service == null) return null;
    return (name: service.name, priceCents: service.priceCents, vatRateId: service.vatRateId, description: service.description);
  }

  @override
  Future<void> change(String itemId, StockServiceChange change, {required StockServiceFacts seen}) async {
    final service = await _service(itemId);
    if (service == null) throw StateError('the service of the item is not there');
    try {
      await _ref.read(saveServiceProvider).changeGoods(
        // what the form showed, not what the list holds by now: the server compares the change with it
        service.copyWith(name: seen.name, priceCents: seen.priceCents, vatRateId: seen.vatRateId, description: seen.description),
        name: change.name,
        priceCents: change.priceCents,
        vatRateId: change.vatRateId,
        description: change.description,
      );
    } on ServiceChangedMeanwhile catch (e, st) {
      Error.throwWithStackTrace(StockServiceMoved(e.values), st);
    }
  }

  /// The service [itemId] is, as last read. The list is read anew when the item is not in it: one made a moment ago
  /// cannot be.
  Future<ServiceItem?> _service(String itemId) async {
    ServiceItem? of(List<ServiceItem> services) => services.where((s) => s.id == itemId).firstOrNull;
    return of(await _ref.read(allServicesProvider.future)) ?? of(await _ref.refresh(allServicesProvider.future));
  }
}
