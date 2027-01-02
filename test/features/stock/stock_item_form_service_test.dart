// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for goods and the service behind it, through the ways the app has: from Services a service whose stock is
// kept opens the form for goods and any other its own sheet; the step to the category, the promotion and the public
// page opens over the form, which keeps what is typed, and asks only what the form does not hold; and nothing of the
// service changes that was not changed by hand.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/widgets/service_sheet.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show allServicesProvider;
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'stock_items_fakes.dart';

final _en = AppLocalizationsEn();

Finder _key(String key) => find.byKey(ValueKey(key));

/// A wine of which every field of the service is filled.
final _wine = ServiceItem(
  id: 'i-Wine', workspaceId: 'ws-1', name: 'Wine', priceCents: 1250, active: true, stockable: true,
  supplyClass: SupplyClass.general, description: 'Red', durationMinutes: 45, category: 'Bar', categoryId: 'cat-1',
  isPublic: true, sortOrder: 3,
  session: const ServiceSessionFacts(level: 'all', roomKind: 'bar'),
  promotion: ItemPromotion(priceCents: 990, from: DateTime(2026, 12), until: DateTime(2027, 1, 31)),
  offerTerms: const ServiceOfferTerms(partySize: 2, feesCents: 50),
);

/// The stock's settings of the wine, which somebody else may change while its form is open.
class _Config extends FakeItemConfig {
  StockItemConfig held = FakeItemConfig.wine;

  /// Somebody else stores [unit] and [barcode].
  void changedElsewhere({required String unit, required String barcode}) => held = StockItemConfig(
    itemId: held.itemId, revision: held.revision + 1, stockable: true, purchasable: true, sellable: true, inventoryUnit: unit,
    tracking: held.tracking, shelfLifeDays: null, units: held.units, codes: [StockCodeDraft(code: barcode, kind: 'own')],
  );

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => held;

  @override
  Future<StockSaved> saveItem(String workspaceId, StockItemConfig config, String requestId) async {
    if (config.revision != held.revision) throw const StockConfigStale();
    return super.saveItem(workspaceId, config, requestId);
  }
}

/// Opens the wine the way the services screen does, at [size]; answers the business's money and the stock's settings.
Future<({DemoMoney money, _Config config})> _open(WidgetTester tester, {ServiceItem? service, Size size = const Size(1440, 900)}) async {
  final opened = service ?? _wine;
  final money = DemoMoney()..services.add(opened);
  final config = _Config();
  // a business that charges VAT: only then a service is asked for its place of supply
  final workspace = FakeWorkspaceRepository.withWorkspace();
  final spaces = workspace.workspaces;
  spaces[0] = spaces[0].copyWith(vatRegime: 'vat_registered');
  await pumpApp(
    tester,
    Consumer(
      builder: (context, ref, _) {
        // the pages of the app keep both read
        ref
          ..watch(currentWorkspaceProvider)
          ..watch(allServicesProvider);
        return Scaffold(
          body: TextButton(
            key: const ValueKey('open'),
            onPressed: () => ServiceEditor.open(context, ref, workspaceId: 'ws-1', service: opened),
            child: const Text('open'),
          ),
        );
      },
    ),
    size: size,
    overrides: [
      ...standardTestOverrides(money: money, workspace: workspace),
      stockConfigCommandsProvider.overrideWithValue(config),
      stockRegistryProvider.overrideWithValue(FakeItemRegistry(money: money)),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.viewStock, WorkspacePermission.manageStock, WorkspacePermission.manageServices,
      }),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement, WorkspaceFeature.promotions}),
    ],
  );
  await settleStock(tester);
  await tester.tap(_key('open'));
  await settleStock(tester);
  return (money: money, config: config);
}

/// Brings [key] into view and taps it.
Future<void> _tap(WidgetTester tester, String key) async {
  // what was typed is drawn first: a line it adds moves what stands below it
  await tester.pump();
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await settleStock(tester);
}

/// Opens the step to what only the service holds, from the form.
Future<void> _further(WidgetTester tester) async {
  if (_key('stock-item-form-service-settings').evaluate().isEmpty) await _tap(tester, 'stock-item-form-more');
  await _tap(tester, 'stock-item-form-service-settings');
}

/// The wine as the business holds it now.
ServiceItem _stored(DemoMoney money) => money.services.singleWhere((s) => s.id == 'i-Wine');

void main() {
  testWidgets('from Services, goods open the form for goods and a service opens its own sheet', (tester) async {
    await _open(tester);
    expect(_key('stock-new-item-price'), findsOneWidget);
    expect(_key('services-duration'), findsNothing);
  });

  testWidgets('the help symbol of the form opens the section of the guide about it', (tester) async {
    await _open(tester);
    final symbols = tester.widgetList<HelpDot>(find.byType(HelpDot));
    expect(symbols.map((s) => s.anchor), [MoneyHelpAnchor.moneyStockItemForm]);
  });

  testWidgets('from Services, a service opens its own sheet', (tester) async {
    await _open(tester, service: _wine.copyWith(stockable: false));
    expect(_key('services-duration'), findsOneWidget);
    expect(_key('services-more'), findsOneWidget);
    expect(_key('stock-new-item-price'), findsNothing);
  });

  testWidgets('the form keeps a price typed before the step to the public page and saves it after', (tester) async {
    final app = await _open(tester);
    await tester.enterText(_key('stock-new-item-price'), '15');
    await _further(tester);
    await _tap(tester, 'services-public');
    await _tap(tester, 'services-save');
    expect(_stored(app.money), _wine.copyWith(isPublic: false), reason: 'the price typed is not saved yet');
    expect(find.widgetWithText(TextField, '15'), findsOneWidget);
    await _tap(tester, 'stock-new-item-save');
    expect(_stored(app.money), _wine.copyWith(isPublic: false, priceCents: 1500));
  });

  testWidgets('saving there after a part of the form was saved puts no older price back', (tester) async {
    final app = await _open(tester);
    app.config.failWith = const StockConfigRefused('codes[0].code', StockRefusal.codeDuplicate);
    await tester.enterText(_key('stock-new-item-price'), '15');
    await tester.enterText(_key('stock-new-item-barcode'), 'OWN-2');
    await _tap(tester, 'stock-new-item-save');
    expect(_stored(app.money).priceCents, 1500);
    await _further(tester);
    await _tap(tester, 'services-public');
    await _tap(tester, 'services-save');
    expect(_stored(app.money), _wine.copyWith(isPublic: false, priceCents: 1500));
  });

  testWidgets('for goods that step names the item and asks only what the form does not hold', (tester) async {
    final app = await _open(tester);
    await _further(tester);
    // Save stands below the fields that scroll, so the two share the sheet and not the scroll view
    final sheet = find.ancestor(of: _key('services-save'), matching: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_ServiceSheet'));
    expect(find.descendant(of: sheet, matching: find.text('Wine')), findsOneWidget);
    for (final key in ['name', 'price', 'description', 'duration', 'sale-unit-field', 'vat-rate-field', 'supply-class-field', 'session-fields']) {
      expect(_key('services-$key'), findsNothing, reason: key);
    }
    expect(find.text(_en.supplyClassLabel), findsNothing);
    for (final key in ['category-field', 'promotion-fields', 'public', 'active']) {
      expect(_key('services-$key'), findsOneWidget, reason: key);
    }
    await _tap(tester, 'services-save');
    expect(_stored(app.money), _wine, reason: 'saved as it was: every field is what it was');
  });

  testWidgets('a new name, price, rate and description change these and nothing else of the service', (tester) async {
    final app = await _open(tester);
    await tester.enterText(_key('stock-new-item-name'), 'Red wine');
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _tap(tester, 'stock-item-form-more');
    await tester.enterText(_key('stock-item-form-description'), 'Dry');
    await _tap(tester, 'stock-new-item-save');
    expect(_key('stock-new-item-save'), findsNothing);
    expect(_stored(app.money), _wine.copyWith(name: 'Red wine', priceCents: 1300, description: 'Dry'));
  });

  testWidgets('somebody else changed the unit: the form says so and shows it, and the next press keeps it', (tester) async {
    final app = await _open(tester);
    app.config.changedElsewhere(unit: 'piece', barcode: 'OWN-1');
    await tester.enterText(_key('stock-new-item-barcode'), 'MINE');
    await _tap(tester, 'stock-new-item-save');
    expect(app.config.savedItems, isEmpty);
    expect(find.textContaining('Somebody else changed this item'), findsOneWidget);
    expect(tester.widget<AppDropdownField<String>>(_key('stock-new-item-unit')).value, 'piece');
    await _tap(tester, 'stock-new-item-save');
    final saved = app.config.savedItems.single.$1;
    expect((saved.inventoryUnit, saved.codes.single.code), ('piece', 'MINE'));
    expect(_key('stock-new-item-save'), findsNothing);
  });

  testWidgets('somebody else changed the barcode too: theirs is named before mine is written over it', (tester) async {
    final app = await _open(tester);
    app.config.changedElsewhere(unit: 'l', barcode: 'THEIRS');
    await tester.enterText(_key('stock-new-item-barcode'), 'MINE');
    await _tap(tester, 'stock-new-item-save');
    expect(find.textContaining('THEIRS'), findsOneWidget);
    await _tap(tester, 'stock-new-item-save');
    expect(app.config.savedItems.single.$1.codes.single.code, 'MINE');
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('no label of the service sheet is cut: ${size.width.round()} wide', (tester) async {
      await _open(tester, service: _wine.copyWith(stockable: false), size: size);
      for (final (field, before, label) in [
        ('services-sale-unit-field', 'services-category-field', _en.servicesSaleUnit),
        ('services-supply-class-field', 'services-vat-rate-field', _en.supplyClassLabel),
      ]) {
        if (field == 'services-supply-class-field') {
          // it stands behind "More"
          await tester.ensureVisible(_key('services-more'));
          await tester.pump();
          await tester.tap(find.descendant(of: _key('services-more'), matching: find.text(_en.featureMore)));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.ensureVisible(_key(field));
        await tester.pump();
        final text = find.descendant(of: _key(field), matching: find.text(label));
        expect(tester.getRect(text).top, greaterThanOrEqualTo(tester.getRect(_key(before)).bottom), reason: '$label stands clear');
        final drawn = tester.renderObject<RenderParagraph>(find.descendant(of: text, matching: find.byType(RichText)));
        expect(drawn.didExceedMaxLines, isFalse, reason: '$label is whole');
      }
    });
  }
}
