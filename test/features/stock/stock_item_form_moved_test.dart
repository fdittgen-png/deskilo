// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for goods while somebody else changes the same item: it stays open and says under the field what is stored
// now; the person takes it or keeps their own. What nobody else touched is not named, and nothing of the stock settings
// is stored by a press that was refused.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/application/save_service.dart';
import 'package:deskilo/features/money/domain/commercial_terms_repository.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show allServicesProvider, vatRatesProvider;
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/presentation/stock_item_form_open.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/stock_items_app.dart' show settleStock;
import 'stock_items_fakes.dart';

final _en = AppLocalizationsEn();

/// The wine as the form is opened with it: 12.50 at the standard rate.
const _wine = ServiceItem(
  id: 'i-Wine', workspaceId: 'ws-1', name: 'Wine', priceCents: 1250, active: true, stockable: true, description: 'Red', vatRateId: 'r-std',
);

/// The stock's settings of the wine; the save of them is refused once while [refuse] holds a refusal.
class _Config extends FakeItemConfig {
  _Config(this.held);

  StockItemConfig held;
  StockConfigFailure? refuse;

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => held;

  @override
  Future<StockSaved> saveItem(String workspaceId, StockItemConfig config, String requestId) async {
    final refusal = refuse;
    refuse = null;
    if (refusal != null) throw refusal;
    return super.saveItem(workspaceId, config, requestId);
  }
}

/// The settings of the wine while it is not sold.
final _kept = StockItemConfig(
  itemId: 'i-Wine', revision: FakeItemConfig.wine.revision, stockable: true, purchasable: true, sellable: false,
  inventoryUnit: 'l', tracking: 'none', shelfLifeDays: null, units: const [], codes: const [],
);

/// The Demo's services, with what each save of a change sends; while [answers] is off none of them is stored or answered.
class _Terms implements CommercialTermsRepository {
  _Terms(this._terms);
  final CommercialTermsRepository _terms;
  final sent = <ServiceValues>[];
  bool answers = true;

  @override
  Future<ServiceItem> updateService(ServiceItem seen, ServiceChange change) async {
    final values = changedServiceValues(seen, change);
    if (values.changed.isNotEmpty) sent.add(values);
    if (!answers) throw TimeoutException('no answer');
    return _terms.updateService(seen, change);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Opens the form for [wine] with the stock settings [config] in a business that charges VAT, `width` wide.
Future<({DemoMoney money, _Config config, _Terms terms})> _open(
  WidgetTester tester, {
  double width = 390,
  ServiceItem wine = _wine,
  StockItemConfig? config,
}) async {
  final money = DemoMoney()..services.add(wine);
  final terms = _Terms(money.commercialTerms);
  final settings = _Config(config ?? FakeItemConfig.wine);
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
            onPressed: () => StockItemForms.openItem(context, ref, workspaceId: 'ws-1', itemId: 'i-Wine'),
            child: const Text('open'),
          ),
        );
      },
    ),
    size: Size(width, 900),
    overrides: [
      ...standardTestOverrides(money: money, workspace: workspace),
      saveServiceProvider.overrideWithValue(SaveService(terms)),
      vatRatesProvider.overrideWith((ref) async => const [
        VatRate(id: 'r-std', label: 'Standard', percent: 20, isDefault: true),
        VatRate(id: 'r-red', label: 'Reduced', percent: 5.5),
        VatRate(id: 'r-zero', label: 'Zero', percent: 0),
      ]),
      stockConfigCommandsProvider.overrideWithValue(settings),
      stockRegistryProvider.overrideWithValue(FakeItemRegistry(money: money)),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.viewStock, WorkspacePermission.manageStock, WorkspacePermission.manageServices,
      }),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.stockManagement}),
    ],
  );
  await settleStock(tester);
  await tester.tap(_key('open'));
  await settleStock(tester);
  return (money: money, config: settings, terms: terms);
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

/// Saves the form.
Future<void> _save(WidgetTester tester) => _tap(tester, 'stock-new-item-save');

/// What the field [key] holds.
String _text(WidgetTester tester, String key) =>
    tester.widget<EditableText>(find.descendant(of: _key(key), matching: find.byType(EditableText))).controller.text;

/// The wine as it is stored.
ServiceItem _stored(DemoMoney money) => money.services.singleWhere((s) => s.id == 'i-Wine');

/// Somebody else stores [change] of the wine as it is stored now.
Future<void> _elsewhere(DemoMoney money, ServiceChange change) => money.commercialTerms.updateService(_stored(money), change);

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('a price changed meanwhile is said under it, the name is not named, ${width.round()} px', (tester) async {
      final (:money, config: _, terms: _) = await _open(tester, width: width);
      await _elsewhere(money, const ServiceChange(priceCents: 1280));
      await tester.enterText(_key('stock-new-item-name'), 'Red wine');
      await tester.enterText(_key('stock-new-item-price'), '13');
      await _save(tester);
      expect(find.textContaining('The price is €12.80 now, you saw €12.50.'), findsOneWidget);
      expect(tester.getRect(_key('moved-price_cents')).top, greaterThanOrEqualTo(tester.getRect(_key('stock-new-item-price')).bottom));
      expect(_key('moved-name'), findsNothing);
      expect(find.text(_en.refusalChangedMeanwhile), findsNothing, reason: 'nobody has to open it again');
      expect(_key('form-sheet-error'), findsNothing, reason: 'the note says it, no second banner');
      expect((_stored(money).name, _stored(money).priceCents), ('Wine', 1280));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('taking the price keeps the name that was typed, and the next save goes through', (tester) async {
    final (:money, config: _, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(priceCents: 1280));
    await tester.enterText(_key('stock-new-item-name'), 'Red wine');
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _save(tester);
    await _tap(tester, 'moved-take-price_cents');
    expect((_text(tester, 'stock-new-item-price'), _text(tester, 'stock-new-item-name')), ('12.80', 'Red wine'));
    expect(_stored(money).name, 'Wine', reason: 'taking a value saves nothing');
    await _save(tester);
    expect(_key('stock-new-item-save'), findsNothing);
    expect((_stored(money).name, _stored(money).priceCents), ('Red wine', 1280));
  });

  testWidgets('the price the form was opened with, typed over the one taken, is a change like any other', (tester) async {
    final (:money, config: _, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(priceCents: 1280));
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _save(tester);
    await _tap(tester, 'moved-take-price_cents');
    await tester.enterText(_key('stock-new-item-price'), '12.50');
    await _save(tester);
    expect(_key('stock-new-item-save'), findsNothing);
    expect(_stored(money).priceCents, 1250);
  });

  testWidgets('a price taken and the item then taken off sale: the price somebody else stored stays, and none is sent', (tester) async {
    final (:money, :config, :terms) = await _open(tester);
    await _elsewhere(money, const ServiceChange(priceCents: 1280));
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _save(tester);
    await _tap(tester, 'moved-take-price_cents');
    terms.sent.clear();
    await _tap(tester, 'stock-item-form-sold');
    await _save(tester);
    expect(_key('stock-new-item-save'), findsNothing);
    expect(terms.sent, isEmpty);
    expect(_stored(money).priceCents, 1280);
    expect(config.savedItems.single.$1.sellable, isFalse);
  });

  testWidgets('the same with a new name and an answer that never came: the second press sends the same again', (tester) async {
    final (:money, config: _, :terms) = await _open(tester);
    await _elsewhere(money, const ServiceChange(priceCents: 1280));
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _save(tester);
    await _tap(tester, 'moved-take-price_cents');
    await tester.enterText(_key('stock-new-item-name'), 'Red wine');
    await _tap(tester, 'stock-item-form-sold');
    terms
      ..sent.clear()
      ..answers = false;
    await _save(tester);
    expect(_key('stock-new-item-save'), findsOneWidget);
    terms.answers = true;
    await _save(tester);
    expect(_key('stock-new-item-save'), findsNothing);
    expect([for (final s in terms.sent) (s.seen.toString(), s.changed.toString())], List.filled(2, ('{name: Wine}', '{name: Red wine}')));
    expect((_stored(money).name, _stored(money).priceCents), ('Red wine', 1280));
  });

  testWidgets('keeping the own price saves it and closes the form', (tester) async {
    final (:money, config: _, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(priceCents: 1280));
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _save(tester);
    await _tap(tester, 'moved-keep-price_cents');
    expect(_key('stock-new-item-save'), findsNothing);
    expect(_stored(money).priceCents, 1300);
  });

  testWidgets('of two values changed meanwhile, keeping one saves nothing while the other is open', (tester) async {
    final (:money, config: _, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(name: 'White wine', priceCents: 1280));
    await tester.enterText(_key('stock-new-item-name'), 'Red wine');
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _save(tester);
    await _tap(tester, 'moved-keep-name');
    expect(_key('stock-new-item-save'), findsOneWidget);
    expect(_stored(money).name, 'White wine');
    await _tap(tester, 'moved-keep-price_cents');
    expect(_key('stock-new-item-save'), findsNothing);
    expect((_stored(money).name, _stored(money).priceCents), ('Red wine', 1300));
  });

  testWidgets('without a decision the next press is refused again and what was typed stays', (tester) async {
    final (:money, config: _, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(priceCents: 1280));
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _save(tester);
    await _save(tester);
    expect(_key('moved-price_cents'), findsOneWidget);
    expect(_text(tester, 'stock-new-item-price'), '13');
    expect(_stored(money).priceCents, 1280);
  });

  testWidgets('a server that does not answer leaves the form open with what was typed', (tester) async {
    (await _open(tester)).terms.answers = false;
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _save(tester);
    expect(_key('form-sheet-error'), findsOneWidget);
    expect(_text(tester, 'stock-new-item-price'), '13');
  });

  testWidgets('a refused price stores nothing of the stock settings, and keeping it stores both', (tester) async {
    final (:money, :config, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(priceCents: 1280));
    await tester.enterText(_key('stock-new-item-price'), '13');
    await tester.enterText(_key('stock-new-item-barcode'), 'MINE');
    await _save(tester);
    expect(config.savedItems, isEmpty);
    await _tap(tester, 'moved-keep-price_cents');
    expect(config.savedItems.single.$1.codes.single.code, 'MINE');
    expect(_stored(money).priceCents, 1300);
  });

  testWidgets('a price kept and stored is what the next one is compared with, also when the settings were refused', (tester) async {
    final (:money, :config, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(priceCents: 1280));
    config.refuse = const StockConfigRefused('codes[0].code', StockRefusal.codeDuplicate);
    await tester.enterText(_key('stock-new-item-price'), '13');
    await tester.enterText(_key('stock-new-item-barcode'), 'MINE');
    await _save(tester);
    await _tap(tester, 'moved-keep-price_cents');
    expect(_stored(money).priceCents, 1300);
    await tester.enterText(_key('stock-new-item-price'), '14');
    await _save(tester);
    expect(_key('stock-new-item-save'), findsNothing);
    expect(_stored(money).priceCents, 1400);
  });

  testWidgets('a rate changed meanwhile is named and taken into its list', (tester) async {
    final (:money, config: _, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(vatRateId: 'r-red'));
    tester.widget<AppDropdownField<String?>>(_key('stock-new-item-vat')).onChanged!('r-zero');
    await settleStock(tester);
    await _save(tester);
    expect(find.textContaining('The VAT rate is Reduced now, you saw Standard.'), findsOneWidget);
    await _tap(tester, 'moved-take-vat_rate_id');
    expect(tester.widget<AppDropdownField<String?>>(_key('stock-new-item-vat')).value, 'r-red');
    await _save(tester);
    expect(_key('stock-new-item-save'), findsNothing);
    expect(_stored(money).vatRateId, 'r-red');
  });

  testWidgets('a description changed meanwhile is said under it although "More" was closed again', (tester) async {
    final (:money, config: _, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(details: ServiceDetails(description: 'White')));
    await _tap(tester, 'stock-item-form-more');
    await tester.enterText(_key('stock-item-form-description'), 'Dry');
    await _tap(tester, 'stock-item-form-more');
    await _save(tester);
    expect(tester.getRect(_key('moved-description')).top, greaterThanOrEqualTo(tester.getRect(_key('stock-item-form-description')).bottom));
    await _tap(tester, 'moved-take-description');
    expect(_text(tester, 'stock-item-form-description'), 'White');
  });

  testWidgets('taken off sale and renamed: the switch is stored, and the form says that the name is not', (tester) async {
    final (:money, :config, terms: _) = await _open(tester);
    await _elsewhere(money, const ServiceChange(name: 'White wine'));
    await tester.enterText(_key('stock-new-item-name'), 'Red wine');
    await _tap(tester, 'stock-item-form-sold');
    await _save(tester);
    expect(config.savedItems.single.$1.sellable, isFalse);
    expect(_key('moved-name'), findsOneWidget);
    expect(
      find.text(_en.stockItemFormPartly(_en.stockItemPartSettings, _en.stockItemPartService, _en.movedValuesTitle)), findsOneWidget);
  });

  testWidgets('put on sale without a price of its own: the note does not say that 0.00 was seen', (tester) async {
    final (:money, config: _, terms: _) = await _open(tester, wine: _wine.copyWith(priceCents: 0), config: _kept);
    await _elsewhere(money, const ServiceChange(priceCents: 1280));
    await _tap(tester, 'stock-item-form-sold');
    await tester.enterText(_key('stock-new-item-price'), '13');
    await _save(tester);
    expect(find.textContaining('The price is €12.80 now, you saw empty.'), findsOneWidget);
  });
}
