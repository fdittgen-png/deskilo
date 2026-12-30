// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the tests of a supplier's bill share: a bill of one line, an order, and the form over repositories that keep what they get.
import 'dart:async';

import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// The purchases of a business, which also keep every bill they were sent.
class BillPurchases extends FakePurchaseRepository {
  final sent = <PurchaseBillDraft>[];

  @override
  Future<String> saveDraft(String workspaceId, String requestId, PurchaseDraft draft) {
    sent.add(draft as PurchaseBillDraft);
    return super.saveDraft(workspaceId, requestId, draft);
  }
}

/// A bill of one line, for a test that is not about its lines.
PurchaseBillDraft oneLineBill({
  required int grossCents,
  int? taxCents,
  String description = '',
  String recognitionKind = 'unresolved',
  PurchasePlace? place,
  String? purchaseId,
  int expectedRevision = 0,
  String? supplierId,
  String reference = '',
  DateTime? originalDate,
  DateTime? dueOn,
  String? currency,
  ExchangeRateEntry? exchangeRate,
  String? sourceBankLineId,
  String? categoryId,
}) => PurchaseBillDraft.withLines(
  lines: [PurchaseLineDraft(grossCents: grossCents, taxCents: taxCents, description: description, recognitionKind: recognitionKind, place: place)],
  purchaseId: purchaseId,
  expectedRevision: expectedRevision,
  supplierId: supplierId,
  reference: reference,
  originalDate: originalDate,
  dueOn: dueOn,
  currency: currency,
  exchangeRate: exchangeRate,
  sourceBankLineId: sourceBankLineId,
  categoryId: categoryId,
);

/// Orders that keep which bill was linked to which of them; [bills] is what was charged and received of one.
class BillOrders extends FakePurchaseOrderRepository {
  BillOrders(this.known, {this.bills, this.linked}) : super(suppliers: () => const [], services: () => const [], now: () => DateTime(2026, 12, 23));

  /// The orders of the business.
  final List<PurchaseOrder> known;
  final Future<OrderBills?> Function(String orderId)? bills;

  /// The order a draft bill already charges.
  final String? linked;
  final links = <(String, String?)>[];

  @override
  Future<List<PurchaseOrder>> fetchOrders(String workspaceId) async => known;

  @override
  Future<OrderBills?> fetchOrderBills(String workspaceId, String orderId) async => bills?.call(orderId);

  @override
  Future<String?> billOrderId(String workspaceId, String purchaseId) async => linked;

  @override
  Future<void> linkBill(String workspaceId, String purchaseId, String? orderId) async => links.add((purchaseId, orderId));
}

/// An order [id] of the supplier 's-1' in [state] with one line per price of [prices], taxed at [vat]; [received] of each has
/// arrived. With [ofItems] its lines buy the items 'item-1', 'item-2' and so on.
PurchaseOrder billOrder(
  String id,
  List<int> prices, {
  double? vat = 20,
  String received = '0',
  PurchaseOrderState state = PurchaseOrderState.sent,
  bool ofItems = false,
}) => PurchaseOrder(
  id: id,
  reference: id,
  supplierId: 's-1',
  supplierName: 'Agence Numa',
  state: state,
  currency: 'EUR',
  revision: 1,
  lines: [
    for (final (i, price) in prices.indexed)
      PurchaseOrderLine(
        lineNo: i + 1,
        serviceId: ofItems ? 'item-${i + 1}' : null,
        description: '$id line ${i + 1}',
        quantity: 2,
        unitPriceCents: price,
        vatRatePercent: vat,
        receivedQuantity: ExactQuantity.parse(received),
      ),
  ],
);

/// The field with the key [key].
Finder billField(String key) => find.byKey(ValueKey(key));

/// The rates of the business of these tests.
const billRates = [
  VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true),
  VatRate(id: 'r-10', label: 'Reduced', percent: 10),
];

/// Shows [body] in a window of [size], with text at [scale], over [purchases] and [orders], on 23 December 2026, in a business
/// whose own currency is the euro.
Future<void> pumpBill(
  WidgetTester tester,
  Widget body, {
  required PurchaseRepository purchases,
  BillOrders? orders,
  Size size = const Size(1440, 900),
  double scale = 1,
  Set<String> features = const {purchaseOrdersKey},
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 23, 10))), realClockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 23, 10))),
        enabledFeatureKeysProvider.overrideWithValue(features),
        purchaseRepositoryProvider.overrideWithValue(purchases),
        purchaseOrderRepositoryProvider.overrideWithValue(orders ?? BillOrders(const [])),
        suppliersProvider.overrideWith((ref, ws) async => const [Supplier(id: 's-1', number: '401', name: 'Agence Numa')]),
        supplierCountryProvider.overrideWith((ref, key) async => ''),
        supplierTermsProvider.overrideWith((ref, key) async => const SupplierTerms(paymentTermDays: 30)),
        paymentTermProfilesProvider.overrideWith((ref, ws) async => const []),
        vatRatesProvider.overrideWith((ref) async => billRates),
        spaceCurrencyProvider.overrideWithValue('EUR'),
        ...overrides,
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: body),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens the form of a new bill over [purchases], from [open] where that is given.
Future<void> openNewBill(
  WidgetTester tester, {
  required PurchaseRepository purchases,
  BillOrders? orders,
  Size size = const Size(1440, 900),
  Set<String> features = const {purchaseOrdersKey},
  List<Override> overrides = const [],
  void Function(BuildContext context)? open,
}) async {
  await pumpBill(
    tester,
    Builder(
      builder: (context) => TextButton(
        key: const ValueKey('open'),
        onPressed: () => open == null ? unawaited(showPurchaseBillDialog(context, 'ws')) : open(context),
        child: const Text('open'),
      ),
    ),
    purchases: purchases,
    orders: orders,
    size: size,
    features: features,
    overrides: overrides,
  );
  await tapBill(tester, 'open');
}

/// Taps the field or button [key]. [settle] is false while something is still being read.
Future<void> tapBill(WidgetTester tester, String key, {bool settle = true}) async {
  await tester.ensureVisible(billField(key));
  await tester.pump();
  await tester.tap(billField(key));
  settle ? await tester.pumpAndSettle() : await tester.pump(const Duration(milliseconds: 400));
}

/// Types [text] into the field [key].
Future<void> typeBill(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(billField(key));
  await tester.enterText(billField(key), text);
  await tester.pumpAndSettle();
}

/// Types the day [text] into the date field [key].
Future<void> dateBill(WidgetTester tester, String key, String text) async {
  final field = find.descendant(of: billField(key), matching: find.byType(EditableText));
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

/// Picks [choice] in the list [key].
Future<void> pickBill(WidgetTester tester, String key, String choice) async {
  await tapBill(tester, key, settle: false);
  await tester.tap(find.textContaining(choice).last);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}
