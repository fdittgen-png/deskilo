// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order in a business that is not registered for VAT: its lines ask for no rate, the price is what the business pays, and no page and
// no paper says "VAT 0". An order written before keeps the rate it names. While it is not known whether the business charges VAT, a line
// is not decided for the person.
import 'dart:async';

import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/purchase_line.dart' show PurchasePurpose;
import 'package:deskilo/features/money/domain/purchase_match.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_report.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/supplier_billed.dart';
import 'package:deskilo/features/money/domain/supplier_item_terms.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_form.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_lines_editor.dart';
import 'package:deskilo/features/money/providers/agreed_articles_provider.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_billed_provider.dart';
import 'package:deskilo/features/money/providers/supplier_item_terms_provider.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:liquify/liquify.dart';

import '../../helpers/screens/purchase_orders_app.dart';

/// The business under the VAT regime [regime].
Workspace _business(String regime) => Workspace(
  id: 'ws',
  name: 'Bar',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
  vatRegime: regime,
);

/// The items carry a rate, as they do after a business gave its registration up.
const _items = [
  ServiceItem(id: 'beer', workspaceId: 'ws', name: 'Beer', priceCents: 900, active: true, vatRateId: 'r-20'),
  ServiceItem(id: 'coffee', workspaceId: 'ws', name: 'Coffee', priceCents: 900, active: true, vatRateId: 'r-20'),
];

final _today = DateTime(2026, 11, 4);

/// What the form of an order reads, in the business that [workspace] answers.
List<Override> _reads(Future<Workspace?> Function() workspace, {List<AgreedArticle>? remembered}) => [
  currentWorkspaceProvider.overrideWith((ref) => workspace()),
  myMemberProvider.overrideWith((ref) async => null),
  myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageServices}),
  enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
  purchaseRepositoryProvider.overrideWithValue(FakePurchaseRepository()),
  businessDayProvider.overrideWithValue(_today),
  supplierBilledProvider.overrideWith((ref, key) async => SupplierBilled.none),
  servicesProvider.overrideWith((ref) async => _items),
  pickableUnitsProvider.overrideWith((ref, workspaceId) => const [LineUnit(code: 'piece'), LineUnit(code: 'box')]),
  itemOrderUnitsProvider.overrideWith(
    (ref, key) async => const ItemOrderUnits(units: [LineUnit(code: 'piece'), LineUnit(code: 'box')], defaultUnit: 'box', inventoryUnit: 'piece'),
  ),
  supplierItemTermsProvider.overrideWith((ref, key) async => const SupplierItemTerms(purchaseUnit: 'box', netPriceCents: 1000, priceCurrency: 'EUR')),
  agreedArticleSaverProvider.overrideWithValue((workspaceId, article, requestId) async => remembered?.add(article)),
  vatRatesProvider.overrideWith((ref) async => const [VatRate(id: 'r-20', label: 'Standard', percent: 20)]),
];

/// Pumps the orders of a business under [regime]; [old] is a draft that was saved before.
Future<FakePurchaseOrderRepository> _open(
  WidgetTester tester,
  Size size, {
  String regime = 'not_subject',
  double scale = 1,
  PurchaseOrderLineDraft? old,
  List<AgreedArticle>? remembered,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final suppliers = FakeSupplierRepository();
  await suppliers.save('ws', const SupplierDraft(name: 'Metro', countryCode: 'FR'));
  final orders = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => _items, now: () => _today);
  if (old != null) await orders.save('ws', 'old', PurchaseOrderDraft(supplierId: suppliers.suppliers.single.id, lines: [old]));
  await tester.pumpWidget(
    purchaseOrdersApp([
      ..._reads(() async => _business(regime), remembered: remembered),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(orders),
    ]),
  );
  await _settle(tester);
  return orders;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await _settle(tester);
}

Future<void> _pick(WidgetTester tester, String key, String option) async {
  await _tap(tester, key);
  await tester.tap(find.textContaining(option).last);
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_key(key));
  await tester.enterText(_key(key), text);
  await tester.pump();
}

/// Types a new order of six boxes of beer at the supplier.
Future<void> _typeBeer(WidgetTester tester) async {
  await _tap(tester, 'purchase-order-new');
  await _pick(tester, 'purchase-order-supplier', 'Metro');
  await _pick(tester, 'purchase-order-item-0', 'Beer');
  await _type(tester, 'purchase-order-qty-0', '6');
}

/// The words in [within]; of a row "label: value" its label.
List<String> _words(WidgetTester tester, Finder within) => [
  for (final t in tester.widgetList<Text>(find.descendant(of: within, matching: find.byType(Text))))
    t.data ?? (t.textSpan?.toPlainText() ?? '').split(':').first,
];

/// Shows the lines of a new order where [workspace] answers what the business is; answers the form.
Future<PurchaseOrderForm> _pumpLines(WidgetTester tester, Future<Workspace?> Function() workspace) async {
  final form = PurchaseOrderForm(null, _items, 'EUR', 'en', workspaceId: 'ws');
  addTearDown(form.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: _reads(workspace),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              form.watch(ref);
              return SingleChildScrollView(
                child: Form(
                  child: PurchaseOrderLinesEditor(form: form, asTable: false, refresh: () {}),
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  form.fields['desc-0'].text = 'Beer';
  form.fields['qty-0'].text = '6';
  form.fields['price-0'].text = '10.00';
  return form;
}

const _oldLine = PurchaseOrderLineDraft(serviceId: 'beer', description: 'Beer', quantity: 6, unit: 'box', unitPriceCents: 1100, vatRatePercent: 20, vatRateId: 'r-20');

void main() {
  for (final (name, size, scale) in [('a phone with text twice as large', const Size(390, 844), 2.0), ('a desk', const Size(1440, 900), 1.0)]) {
    testWidgets('on $name an order without VAT asks for no rate and says what the business pays', (tester) async {
      final orders = await _open(tester, size, scale: scale);
      await _typeBeer(tester);
      expect(_key('purchase-order-vat-0'), findsNothing);
      expect(find.text('Price including tax'), findsWidgets);
      expect(find.text('Price before VAT'), findsNothing);
      final summary = _words(tester, _key('purchase-order-summary'));
      expect(summary, contains('Total'));
      expect(summary, isNot(anyOf(contains('Net'), contains('VAT'))));
      await _tap(tester, 'purchase-order-save');
      expect(tester.takeException(), isNull);
      final order = orders.orders.single;
      expect((order.lines.single.vatRatePercent, order.lines.single.vatRateId, order.totalCents), (null, null, 6000));
    });

    testWidgets('on $name the page of an order without VAT has no line for it', (tester) async {
      final orders = await _open(tester, size, scale: scale, old: const PurchaseOrderLineDraft(serviceId: 'beer', description: 'Beer', quantity: 6, unit: 'box', unitPriceCents: 1100));
      final reference = orders.orders.single.reference;
      await openOrder(tester, reference);
      final words = _words(tester, _key('purchase-order-lines-$reference'));
      expect(words, containsAll(['Price including tax', 'Total including tax']));
      expect(words, isNot(anyOf(contains('VAT'), contains('Price before VAT'), contains('Total before VAT'))));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an order from before keeps its rate: it is shown, and saving again takes nothing away', (tester) async {
    final remembered = <AgreedArticle>[];
    final orders = await _open(tester, const Size(1440, 900), old: _oldLine, remembered: remembered);
    final before = orders.orders.single;
    await openOrder(tester, before.reference);
    expect(_words(tester, _key('purchase-order-lines-${before.reference}')), containsAll(['VAT', 'Price before VAT']));
    await _tap(tester, 'purchase-order-edit-${before.reference}');
    expect(find.descendant(of: _key('purchase-order-vat-0'), matching: find.textContaining('20')), findsWidgets);
    expect(find.text('Price before VAT'), findsWidgets);
    expect(_words(tester, _key('purchase-order-summary')), containsAll(['Net', 'VAT']));
    // its price is without tax, and the supplier's article holds here what the business pays: it is not to be remembered
    expect(_key('purchase-order-remember-0'), findsNothing);
    // a line added now has no rate, and no field for one
    await _tap(tester, 'purchase-order-add-line');
    await _pick(tester, 'purchase-order-item-1', 'Coffee');
    await _type(tester, 'purchase-order-qty-1', '1');
    expect(_key('purchase-order-vat-1'), findsNothing);
    await _tap(tester, 'purchase-order-save');
    expect(tester.takeException(), isNull);
    final after = orders.orders.single;
    expect([for (final l in after.lines) (l.serviceId, l.unitPriceCents, l.vatRatePercent)], [('beer', 1100, 20), ('coffee', 1000, null)]);
    expect((after.lines.first.vatCents, after.totalCents), (before.vatCents, before.totalCents + 1000));
  });

  testWidgets('"No VAT" picked on an old line takes its rate away, and the field stays to pick it again', (tester) async {
    final orders = await _open(tester, const Size(1440, 900), old: _oldLine);
    await openOrder(tester, orders.orders.single.reference);
    await _tap(tester, 'purchase-order-edit-${orders.orders.single.reference}');
    await _pick(tester, 'purchase-order-vat-0', 'No VAT');
    expect(_key('purchase-order-vat-0'), findsOneWidget);
    await _tap(tester, 'purchase-order-save');
    expect(orders.orders.single.lines.single.vatRatePercent, isNull);
  });

  testWidgets('a new price of an order without VAT is remembered as it was paid', (tester) async {
    final remembered = <AgreedArticle>[];
    await _open(tester, const Size(1440, 900), remembered: remembered);
    await _typeBeer(tester);
    await _type(tester, 'purchase-order-price-0', '11.00');
    await _tap(tester, 'purchase-order-save-sent');
    expect(remembered.single.netPriceCents, 1100);
  });

  testWidgets('a business registered for VAT is asked for the rate as before', (tester) async {
    final orders = await _open(tester, const Size(1440, 900), regime: 'vat_registered');
    await _typeBeer(tester);
    expect(_key('purchase-order-vat-0'), findsOneWidget);
    expect(find.text('Price before VAT'), findsWidgets);
    expect(_words(tester, _key('purchase-order-summary')), containsAll(['Net', 'VAT']));
    await _tap(tester, 'purchase-order-save');
    expect((orders.orders.single.lines.single.vatRatePercent, orders.orders.single.totalCents), (20, 7200));
  });

  for (final (name, answer) in [
    ('is not read yet', () => Completer<Workspace?>().future),
    ('could not be read', () => Future<Workspace?>.error(StateError('no answer'))),
  ]) {
    testWidgets('while the business $name, a line is asked for its rate and stays undecided', (tester) async {
      final form = await _pumpLines(tester, answer);
      expect(_key('purchase-order-vat-0'), findsOneWidget);
      expect(form.errors(AppLocalizationsEn(), 'en').keys, contains('vat-0'));
    });
  }

  testWidgets('a rate picked before the business was read is not sent once it charges no VAT', (tester) async {
    final answer = Completer<Workspace?>();
    final form = await _pumpLines(tester, () => answer.future);
    form.pickVat(0, const VatRate(id: 'r-20', label: 'Standard', percent: 20));
    expect(form.draft('en').vatCents, 1200);
    answer.complete(_business('not_subject'));
    await _settle(tester);
    expect(_key('purchase-order-vat-0'), findsNothing);
    expect(form.errors(AppLocalizationsEn(), 'en').keys, isNot(contains('vat-0')));
    expect((form.draft('en').lines.single.vatRateId, form.draft('en').totalCents), (null, 6000));
  });

  group('what follows an order without VAT', () {
    PurchaseOrder order({double? percent}) => PurchaseOrder(
      id: 'o',
      reference: '2026-0001',
      supplierId: 's',
      supplierName: 'Metro',
      state: PurchaseOrderState.received,
      currency: 'EUR',
      revision: 1,
      lines: [
        PurchaseOrderLine(lineNo: 1, serviceId: 'beer', description: 'Beer', quantity: 6, unit: 'box', unitPriceCents: 2000, vatRatePercent: percent, receivedQuantity: orderQuantityOf(6)),
      ],
    );

    test('a bill of the same total matches without a difference', () {
      final bill = MatchBill(
        id: 'b',
        currency: 'EUR',
        pending: true,
        lines: [
          MatchBillLine.ofDraft(
            billLinesOf(OrderBills(order: order(), receipts: const [], bills: const []), useOf: (_) => (purpose: PurchasePurpose.operating, isService: false, deductiblePct: 0)).single,
          ),
        ],
      );
      expect(bill.lines.single.netCents, 12000);
      final compared = compareBill(of: OrderBills(order: order(), receipts: const [], bills: [bill]), billCurrency: 'EUR', proposed: bill.lines, billId: 'b');
      expect((compared.exposureCents, compared.lines.single.unmatched.isZero), (0, true));
    });

    for (final (name, percent, chargesVat, net) in [
      ('without VAT names the total alone', null, false, false),
      ('in a business with VAT names the net amount', null, true, true),
      ('from before names its net amount and its VAT', 20.0, true, true),
    ]) {
      test('the printed order $name', () {
        final data = purchaseOrderReportData(
          order(percent: percent),
          supplier: null,
          format: (money: (m) => '$m', date: (d) => '$d', quantity: (q) => '$q', priced: (a, {required gross}) => a),
          issued: (on: _today, by: 'Bar', chargesVat: chargesVat),
        );
        final body = Template.parse(defaultBandsForDoc('purchase_order', AppLocalizationsEn()).body, data: data).render();
        expect(body.contains('Net |'), net);
        expect(body.contains('VAT |'), percent != null);
        expect(body, contains(percent == null ? '= Total | 12000' : '= Total | 14400'));
      });
    }
  });
}
