// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier bill starts at once its order is picked and goods of it were accepted, and what its lines are
// proposed for a supplier, an item and a category.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/trace/trace_logger.dart';
import '../../domain/expense_category.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_bill_presets.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_proposals.dart';
import '../../domain/service_item.dart';
import '../../domain/supplier_billed.dart';
import '../../providers/credit_providers.dart';
import '../../providers/item_rates_provider.dart';
import '../../providers/money_providers.dart';
import '../../providers/purchase_order_providers.dart';
import '../../providers/purchase_providers.dart';
import '../../providers/supplier_billed_provider.dart';
import '../../providers/supplier_providers.dart';
import '../screens/money_view_data.dart';

/// The order [order] with its bills. Null when those bills could not be read and goods were accepted: the person then enters
/// the amounts from the paper, since the order's total would be a figure nobody owes.
Future<({OrderBills of, UnitStep? step})?> readBillOrder(WidgetRef ref, String workspaceId, PurchaseOrder order) async {
  if (order.lines.every((l) => l.receivedQuantity.isZero)) {
    return (of: OrderBills(order: order, receipts: const [], bills: const []), step: null);
  }
  try {
    final bills = ref.read(orderBillsProvider((workspaceId: workspaceId, orderId: order.id)).future);
    final step = ref.read(purchaseUnitStepProvider(workspaceId).future);
    final of = await bills;
    return of == null ? null : (of: of, step: await step);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'what the accepted goods leave to charge was not read', error: e, stackTrace: st);
    return null;
  }
}

/// What the presets of a bill's lines are worked out from, for one supplier.
class BillPresetReads {
  const BillPresetReads({required this.setting, required this.billed, required this.categories, required this.items, required this.groupRates});

  final BillVatSetting setting;
  final SupplierBilled billed;
  final List<ExpenseCategory> categories;
  final List<ServiceItem> items;
  final Map<String, ({String? sale, String? purchase})> groupRates;

  /// Reads them; what cannot be read proposes nothing.
  static Future<BillPresetReads> read(WidgetRef ref, String workspaceId, String? supplierId, {required bool withItems}) async {
    final home = MoneyViewData.homeCountry(ref);
    final chargesVat = ref.read(businessChargesVatProvider);
    final categoriesOn = MoneyViewData.gates(ref).expenseCategoriesOn;
    Future<T> or<T>(Future<T> read, T otherwise) async {
      try {
        return await read;
      } on Object catch (e, st) {
        TraceLogger.instance.warn('money', 'a preset of the bill was not read', error: e, stackTrace: st);
        return otherwise;
      }
    }

    final key = supplierId == null ? null : (workspaceId: workspaceId, supplierId: supplierId);
    final rates = or(ref.read(vatRatesProvider.future), const <VatRate>[]);
    final country = key == null ? Future.value('') : or(ref.read(supplierCountryProvider(key).future), '');
    final billed = key == null ? Future.value(SupplierBilled.none) : or(ref.read(supplierBilledProvider(key).future), SupplierBilled.none);
    final categories = categoriesOn ? or(ref.read(expenseCategoriesProvider(workspaceId).future), const <ExpenseCategory>[]) : Future.value(const <ExpenseCategory>[]);
    final items = withItems ? or(ref.read(servicesProvider.future), const <ServiceItem>[]) : Future.value(const <ServiceItem>[]);
    final groups = withItems
        ? or(ref.read(itemRatesInForceProvider(workspaceId).future), const <String, ({String? sale, String? purchase})>{})
        : Future.value(const <String, ({String? sale, String? purchase})>{});
    return BillPresetReads(
      setting: (
        businessChargesVat: chargesVat,
        place: SupplierPlace.of(supplier: await country, business: home),
        rates: await rates,
      ),
      billed: await billed,
      categories: await categories,
      items: await items,
      groupRates: await groups,
    );
  }

  /// What the line of [itemId] is for.
  ({PurchasePurpose purpose, bool isService}) purposeOf(String? itemId) => proposeBillPurpose(
    itemIsForResale: items.any((i) => i.id == itemId && i.sellable && i.kind == ItemKind.product),
    billed: billed,
  );

  /// The VAT a line of [itemId] for [purpose] starts at, on a bill under [categoryId]; [orderLine] is the one it charges.
  BillVatPreset vatOf({required PurchasePurpose purpose, String? itemId, String? categoryId, PurchaseOrderLine? orderLine}) {
    final item = items.where((i) => i.id == itemId).firstOrNull;
    return proposeBillVat(
      setting: setting,
      purpose: purpose,
      billed: billed,
      orderLine: orderLine,
      item: item == null ? null : (groupRateId: groupRates[item.id]?.purchase, ownRateId: item.vatRateId),
      category: categories.where((c) => c.id == categoryId).firstOrNull,
    );
  }
}
