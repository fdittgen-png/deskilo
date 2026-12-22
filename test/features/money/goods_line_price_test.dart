// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price of a picked item, through the app's own wiring: only the repositories are fakes, and each answers after a
// pause, long enough for a provider nobody listens to to be disposed. An invoice line takes the catalogue's price, a
// quotation's or an order's line the one the server configures; a read that fails is said under the price field, and a
// price typed by hand is never replaced.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/format/amount_input.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/standalone/goods_unit_field.dart';
import 'package:deskilo/features/money/presentation/standalone/line_pricing.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/unit_conversions.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../stock/stock_items_fakes.dart';

const _pause = Duration(milliseconds: 20);
const _mugs = InvoiceGoodsItem(id: 'mugs', name: 'Mugs', unit: 'piece');

/// A stock that keeps the mugs in pieces and answers late, or not at all while [down].
class _LateStock extends FakeItemConfig {
  bool down = false;

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async {
    await Future<void>.delayed(_pause);
    if (down) throw StateError('unreached');
    return StockItemConfig(
      itemId: itemId,
      revision: 1,
      stockable: true,
      purchasable: true,
      sellable: true,
      inventoryUnit: 'piece',
      tracking: 'none',
      shelfLifeDays: null,
      units: const [],
      codes: const [],
    );
  }
}

/// The units of the business, answered late.
class _LateUnits implements WorkspaceUnits {
  @override
  Future<List<WorkspaceUnit>> units(String workspaceId) => Future.delayed(_pause, () => builtInUnits);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// No conversion of the business's own, answered late.
class _LateConversions implements UnitConversions {
  @override
  Future<List<UnitConversion>> conversions(String workspaceId) => Future.delayed(_pause, () => const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The catalogue, which sells the mugs at 20.00.
DemoMoney _catalogue() =>
    DemoMoney()..services.add(const ServiceItem(id: 'mugs', workspaceId: 'ws-1', name: 'Mugs', priceCents: 2000, active: true));

/// Picks the mugs on a new line through the wiring of the app over the late repositories; the line afterwards.
Future<StandaloneLineForm> _pick(WidgetTester tester, {_LateStock? stock, LinePricing? pricing, String typed = ''}) async {
  final form = StandaloneLineForm();
  addTearDown(form.dispose);
  final container = ProviderContainer(
    overrides: [
      ...standardTestOverrides(money: _catalogue()),
      stockConfigCommandsProvider.overrideWithValue(stock ?? _LateStock()),
      workspaceUnitsProvider.overrideWithValue(_LateUnits()),
      unitConversionsProvider.overrideWithValue(_LateConversions()),
    ],
  );
  addTearDown(container.dispose);
  form.sell(_mugs);
  form.price.text = typed;
  final words = (workspaceId: 'ws-1', locale: 'en', labelOf: (LineUnit u) => u.code, pricing: pricing);
  await tester.runAsync(() async {
    // the business is open, as it is behind an editor's page
    container.listen(currentWorkspaceProvider, (_, _) {});
    for (var i = 0; i < 50 && container.read(currentWorkspaceProvider).value == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await startGoodsLine(container, form, 'mugs', words, done: () {});
  });
  return form;
}

void main() {
  testWidgets('an invoice line takes the price of the item picked', (tester) async {
    final form = await _pick(tester);
    expect(form.goodsUnit?.code, 'piece');
    expect(form.price.text, amountInputText(2000, currency: 'EUR', locale: 'en'));
    expect(form.priceProblem, isNull);
  });

  testWidgets('a line of a quotation or an order takes the price the server configures', (tester) async {
    const format = AppFormat(locale: 'en', currencyCode: 'EUR');
    final pricing = LinePricing(
      read: (_) => Future.delayed(
        _pause,
        () => const ConfiguredLinePrice(unitPrice: '20.00', price: LinePrice(LinePriceSource.list, listUnitPrice: '20.00')),
      ),
      document: () => (memberId: null, onDate: null, currency: null, discount: null),
      format: () => format,
      currency: 'EUR',
      changed: () {},
    );
    final form = await _pick(tester, pricing: pricing);
    expect(num.parse(form.priceText(format.locale)), 20);
  });

  testWidgets('a price typed by hand stays', (tester) async {
    expect((await _pick(tester, typed: '17.50')).price.text, '17.50');
    expect((await _pick(tester, typed: '17.50', stock: _LateStock()..down = true)).price.text, '17.50');
  });

  testWidgets('a price that could not be read is said under the field of an invoice line', (tester) async {
    final form = await _pick(tester, stock: _LateStock()..down = true);
    expect(form.price.text, isEmpty);
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StandaloneLineEditor(
                index: 0,
                form: form,
                rates: const [],
                goods: const [_mugs],
                workspaceId: 'ws-1',
                onChanged: () {},
                onRemove: null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(AppLocalizationsEn().linePriceUnread), findsOneWidget);
    expect(find.byKey(const ValueKey('standalone-line-0-price-reset')), findsNothing);
  });
}
