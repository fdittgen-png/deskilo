// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo as the server: a quote or an order whose variant is still to be chosen is kept without a price and names the
// variant as missing, is not sent, and is complete once one is chosen. The price of an invoice line is answered where
// neither quotes nor orders are on, for whoever may issue the invoices.
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/line_price_provider.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/stock/stock_items_fakes.dart';
import '../../helpers/replacing_overrides.dart';

/// A stock that keeps the mugs in pieces, in a red and a blue variant; the red one costs [red], the blue one as the item.
class _Mugs extends FakeItemConfig {
  _Mugs({this.red});

  final int? red;

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => StockItemConfig(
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

  @override
  Future<List<StockVariant>> variants(String workspaceId, String itemId) async => [
    StockVariant(id: 'v-red', values: const {}, priceCents: red, active: true, label: 'Colour: Red'),
    const StockVariant(id: 'v-blue', values: {}, priceCents: null, active: true, label: 'Colour: Blue'),
  ];
}

/// Two mugs at the price the editor showed, in [variant].
StandaloneLine _mugs({String? variant}) => StandaloneLine(
  description: 'Mugs',
  quantity: '2',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '8.9',
  itemId: 'demo-item-mugs',
  supply: 'goods',
  variantId: variant,
  price: const LinePrice(LinePriceSource.list),
);

/// The reader of the open Demo space with [mugs] in stock, the [features] on and the rights [held].
Future<(LinePriceReader, String)> _reader(
  _Mugs mugs, {
  Set<String> features = const {'customerQuotes', 'salesOrders'},
  Set<WorkspacePermission> held = const {WorkspacePermission.issueInvoices},
}) async {
  final container = ProviderContainer(
    overrides: replacingOverrides(demoOverrides(DemoFixture.build()), [
      stockConfigCommandsProvider.overrideWithValue(mugs),
      enabledFeatureKeysProvider.overrideWithValue(features),
      myPermissionsProvider.overrideWithValue(held),
    ]),
  )..listen(currentWorkspaceProvider, (_, _) {});
  addTearDown(container.dispose);
  final workspace = (await container.read(currentWorkspaceProvider.future))!;
  return (container.read(linePriceReaderProvider), workspace.id);
}

void main() {
  final day = DateTime(2026, 11, 21);

  test('a quote waits for its variant without a price, and is sent once one is chosen', () async {
    final (prices, ws) = await _reader(_Mugs(red: 990));
    final quotes = FakeCustomerQuoteRepository(clock: () => day)..linePrices = prices;
    QuoteDraftInput input(StandaloneLine line) => QuoteDraftInput(subjectId: 'c-1', lines: [line], issuedOn: day);
    final saved = await quotes.saveDraft(ws, input: input(_mugs()));
    expect(saved.missing, unorderedEquals(['line_1_unit_price', 'line_1_variant']));
    final draft = (await quotes.quote(ws, saved.quoteId)).draft!;
    expect(draft.lines.single.unitPrice, isEmpty, reason: 'nobody typed a price');
    expect(draft.missing, saved.missing);
    await expectLater(
      quotes.send(ws, saved.quoteId, revision: saved.revision, version: saved.version),
      throwsA(isA<QuoteRefusal>().having((e) => e.missing, 'missing', contains('line_1_variant'))),
    );

    final chosen = await quotes.saveDraft(
      ws,
      input: input(_mugs(variant: 'v-red')),
      quoteId: saved.quoteId,
      expectedVersion: saved.version,
    );
    expect(chosen.missing, isEmpty);
    expect((await quotes.quote(ws, saved.quoteId)).draft!.lines.single.unitPrice, '9.9');
    await quotes.send(ws, saved.quoteId, revision: chosen.revision, version: chosen.version);
  });

  test('an order names the open variant too, and keeps its price where no variant has one of its own', () async {
    final (prices, ws) = await _reader(_Mugs());
    final orders = FakeCustomerOrderRepository(clock: () => day)..linePrices = prices;
    final saved = await orders.saveDraft(ws, input: OrderDraftInput(subjectId: 'c-1', lines: [_mugs()], orderedOn: day));
    expect(saved.missing, ['line_1_variant']);
    expect((await orders.orderById(ws, saved.orderId)).draft!.lines.single.unitPrice, '8.9');
    await expectLater(
      orders.confirm(ws, saved.orderId, revision: saved.revision, version: saved.version),
      throwsA(isA<OrderRefusal>().having((e) => e.missing, 'missing', ['line_1_variant'])),
    );
  });

  test('the price of an invoice line is answered to whoever may issue it, with quotes and orders off', () async {
    Future<String?> price(Set<String> features, Set<WorkspacePermission> held) async {
      final (prices, ws) = await _reader(_Mugs(red: 990), features: features, held: held);
      return (await prices.linePrice(ws, const LinePriceQuestion(itemId: 'demo-item-mugs', unit: 'piece', variantId: 'v-red'))).unitPrice;
    }

    Matcher refused(QuoteRefusalKind kind) => throwsA(isA<QuoteRefusal>().having((e) => e.kind, 'kind', kind));
    const issuer = {WorkspacePermission.issueInvoices};
    expect(await price(const {'standaloneInvoicing'}, issuer), '9.9');
    await expectLater(price(const {'standaloneInvoicing'}, const {}), refused(QuoteRefusalKind.notAllowed));
    await expectLater(price(const {}, issuer), refused(QuoteRefusalKind.featureOff));
  });
}
