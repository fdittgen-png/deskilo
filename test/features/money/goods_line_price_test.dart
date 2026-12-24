// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price of a picked item, through the app's own wiring: only the repositories are fakes, and each answers some
// turns of the event loop later, late enough for a provider nobody listens to to be disposed. The line of an invoice, a
// quotation or an order takes the price the server configures; a read that fails is said under the price field, and a
// price typed by hand is never replaced.
import 'package:deskilo/core/format/amount_input.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/presentation/standalone/goods_unit_field.dart';
import 'package:deskilo/features/money/presentation/standalone/line_pricing.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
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
import '../../helpers/real_async.dart';
import '../stock/stock_items_fakes.dart';

/// Lets the event loop turn often enough for a provider nobody listens to to be disposed, without a wait on the clock.
Future<void> _pause() async {
  for (var turn = 0; turn < 5; turn++) {
    await Future<void>.delayed(Duration.zero);
  }
}

const _mugs = InvoiceGoodsItem(id: 'mugs', name: 'Mugs', unit: 'piece');

/// A stock that keeps the mugs in pieces and answers late, or not at all while [down].
class _LateStock extends FakeItemConfig {
  bool down = false;

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async {
    await _pause();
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
  Future<List<WorkspaceUnit>> units(String workspaceId) => _pause().then((_) => builtInUnits);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// No conversion of the business's own, answered late.
class _LateConversions implements UnitConversions {
  @override
  Future<List<UnitConversion>> conversions(String workspaceId) => _pause().then((_) => const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The server's answer for the mugs, given late: 20.00, the list price.
Future<ConfiguredLinePrice> _server(LinePriceQuestion _) => _pause().then(
  (_) => const ConfiguredLinePrice(unitPrice: '20', price: LinePrice(LinePriceSource.list, listUnitPrice: '20')),
);

/// Picks the mugs on a new line through the wiring of the app over the late repositories; the line afterwards.
Future<StandaloneLineForm> _pick(WidgetTester tester, {_LateStock? stock, String typed = ''}) async {
  final form = StandaloneLineForm();
  addTearDown(form.dispose);
  final container = ProviderContainer(
    overrides: [
      ...standardTestOverrides(),
      stockConfigCommandsProvider.overrideWithValue(stock ?? _LateStock()),
      workspaceUnitsProvider.overrideWithValue(_LateUnits()),
      unitConversionsProvider.overrideWithValue(_LateConversions()),
    ],
  );
  addTearDown(container.dispose);
  form.sell(_mugs);
  if (typed.isNotEmpty) {
    form.price.text = typed;
    form.priceTyped();
  }
  final prices = LinePricing(
    read: _server,
    document: () => (memberId: 'm-1', onDate: null, currency: null, discount: null),
    format: () => const AppFormat(locale: 'en', currencyCode: 'EUR'),
    currency: 'EUR',
    changed: () {},
  );
  addTearDown(prices.close);
  final words = (workspaceId: 'ws-1', locale: 'en', labelOf: (LineUnit u) => u.code, pricing: prices);
  await tester.runAsync(() async {
    // the business is open, as it is behind an editor's page
    container.listen(currentWorkspaceProvider, (_, _) {});
    await untilReal(() => container.read(currentWorkspaceProvider).value != null, what: 'the open business');
    await startGoodsLine(container, form, 'mugs', words, done: () {});
  });
  return form;
}

void main() {
  testWidgets('a line takes the price the server configures for the item picked', (tester) async {
    final form = await _pick(tester);
    expect(form.goodsUnit?.code, 'piece');
    expect(form.price.text, amountInputText(2000, currency: 'EUR', locale: 'en'));
    expect(form.priceProblem, isNull);
    expect(form.priced?.source, LinePriceSource.list, reason: 'the list price, said as such');
    expect(form.gross, isTrue, reason: 'the server states its prices with the tax in them');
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
