// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's configured prices follow the server's rules: the negotiated price, else the lower of the promotion and the
// list price less the negotiated percentage, by the document's date and only in the business's currency; a typed price
// is kept, an accepted one is not worked out again, and a price that moved is refused at the confirmation.
import 'package:deskilo/core/demo/data/demo_line_prices.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart' show demoUnitPriceCents;
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/providers/line_price_provider.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = demoFirstSpaceId;
final _today = DateTime(2026, 11, 21);

/// One item, the mugs, at 50.00 a piece; a box holds six and a carton twelve, by the Demo's own stock.
class _Sources implements DemoPriceSources {
  int list = 5000;
  int? promo;

  /// The deal of the customer c-1.
  DemoDealPrice? deal;

  @override
  String currency = 'EUR';
  @override
  DateTime today = _today;
  @override
  bool negotiationsOn = true;
  @override
  bool promotionsOn = true;

  @override
  DemoCataloguePrice? catalogue(String itemId) =>
      itemId == 'demo-item-mugs' ? (listCents: list, promoCents: promo) : null;
  @override
  DemoDealPrice? dealOf(String memberId, String itemId) => memberId == 'c-1' ? deal : null;
  @override
  Future<DemoSoldAs?> soldAs(String workspaceId, String itemId, {required String unit, String? variantId}) async {
    final config = await DemoStockConfigCommands(_ws).item(workspaceId, itemId);
    return (
      ownCents: null,
      inUnit: (int cents, {required bool own}) => demoUnitPriceCents(config, unit, cents, const [], own: own),
    );
  }
}

DemoDealPrice _deal({double? percent, int? price, DateTime? from}) =>
    (validFrom: from ?? DateTime(2026), percent: percent, itemCents: price);

const _mugs = StandaloneLine(
  description: 'Mugs',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unitPrice: '',
  itemId: 'demo-item-mugs',
  supply: 'goods',
  price: LinePrice.none,
);

/// A line of neither an item nor a service, priced by hand.
const _delivery = StandaloneLine(
  description: 'Delivery',
  quantity: '1',
  unitCode: 'job',
  unitLabel: 'job',
  unitPrice: '6',
);

void main() {
  late _Sources sources;
  setUp(() => sources = _Sources());

  Future<(String?, LinePriceSource)> price({String? member = 'c-1', String unit = 'piece', DateTime? on, String? currency}) async {
    final p = await DemoLinePrices(sources).linePrice(
      _ws,
      LinePriceQuestion(itemId: 'demo-item-mugs', unit: unit, memberId: member, onDate: on, currency: currency),
    );
    return (p.unitPrice, p.price.source);
  }

  test('the promotion of 42 beats 10 % off 50, and a price of 45 agreed for the item beats both', () async {
    expect(await price(), ('50', LinePriceSource.list));
    sources.deal = _deal(percent: 10);
    expect(await price(), ('45', LinePriceSource.negotiatedDiscount));
    sources.promo = 4200;
    expect(await price(), ('42', LinePriceSource.promo));
    sources.deal = _deal(percent: 10, price: 4500);
    expect(await price(), ('45', LinePriceSource.negotiatedPrice));
    expect(await price(member: 'c-2'), ('42', LinePriceSource.promo), reason: 'the deal is of one customer');
    expect(await price(member: null), ('42', LinePriceSource.promo));
  });

  test('a deal counts from its first day, by the document\'s date', () async {
    sources.deal = _deal(price: 4500, from: DateTime(2026, 12));
    expect(await price(on: DateTime(2026, 11, 30)), ('50', LinePriceSource.list));
    expect(await price(on: DateTime(2026, 12)), ('45', LinePriceSource.negotiatedPrice));
  });

  test('a price from a deal names the deal\'s first day; a lower promotion names none', () async {
    Future<DateTime?> since() async => (await DemoLinePrices(sources).linePrice(
      _ws,
      const LinePriceQuestion(itemId: 'demo-item-mugs', unit: 'piece', memberId: 'c-1'),
    )).price.agreedFrom;
    expect(await since(), isNull);
    sources.deal = _deal(price: 4500, from: DateTime(2026, 3));
    expect(await since(), DateTime(2026, 3));
    sources.deal = _deal(percent: 10, from: DateTime(2026, 4));
    expect(await since(), DateTime(2026, 4));
    sources.promo = 4200;
    expect(await since(), isNull);
  });

  test('each feature off leaves the prices as if its part were not there', () async {
    sources
      ..deal = _deal(price: 4500)
      ..promo = 4200
      ..negotiationsOn = false;
    expect(await price(), ('42', LinePriceSource.promo));
    sources.promotionsOn = false;
    expect(await price(), ('50', LinePriceSource.list));
  });

  test('a unit takes its share, a unit the item does not convert to and another currency have no price', () async {
    sources.deal = _deal(price: 4500);
    expect(await price(unit: 'box'), ('270', LinePriceSource.negotiatedPrice));
    expect(await price(unit: 'kg'), (null, LinePriceSource.none));
    expect(await price(currency: 'USD'), (null, LinePriceSource.none), reason: 'the workspace amount is never used');
  });

  group('the documents', () {
    late FakeCustomerQuoteRepository quotes;
    late FakeCustomerOrderRepository orders;
    setUp(() {
      quotes = FakeCustomerQuoteRepository(clock: () => _today)..linePrices = DemoLinePrices(sources);
      orders = FakeCustomerOrderRepository(clock: () => _today)
        ..linePrices = DemoLinePrices(sources)
        ..quoteOf = quotes.forOrder;
    });

    OrderDraftInput input(StandaloneLine line) => OrderDraftInput(subjectId: 'c-1', lines: [line], orderedOn: _today);

    test('a typed price survives an edit of the quantity; one asked for again is the configured one', () async {
      final saved = await orders.saveDraft(_ws, input: input(_mugs.copyWith(unitPrice: '47').withPrice(LinePrice.manual)));
      var line = (await orders.orderById(_ws, saved.orderId)).draft!.lines.single;
      expect((line.unitPrice, line.price?.source), ('47', LinePriceSource.manual));
      final again = await orders.saveDraft(
        _ws,
        input: input(line.copyWith(quantity: '20')),
        orderId: saved.orderId,
        expectedVersion: saved.version,
      );
      line = (await orders.orderById(_ws, saved.orderId)).draft!.lines.single;
      expect((line.quantity, line.unitPrice), ('20', '47'));
      await orders.saveDraft(
        _ws,
        input: input(line.withPrice(LinePrice.none)),
        orderId: saved.orderId,
        expectedVersion: again.version,
      );
      line = (await orders.orderById(_ws, saved.orderId)).draft!.lines.single;
      expect((line.unitPrice, line.grossPrice, line.price?.source), ('50', true, LinePriceSource.list));
    });

    test('an app that does not know the source keeps every price it shows', () async {
      final saved = await orders.saveDraft(_ws, input: input(_mugs));
      final line = (await orders.orderById(_ws, saved.orderId)).draft!.lines.single;
      final same = await orders.saveDraft(
        _ws,
        input: input(line.withPrice(null)),
        orderId: saved.orderId,
        expectedVersion: saved.version,
      );
      expect((await orders.orderById(_ws, saved.orderId)).draft!.lines.single.price?.source, LinePriceSource.list);
      await orders.saveDraft(
        _ws,
        input: input(line.withPrice(null).copyWith(unitPrice: '48')),
        orderId: saved.orderId,
        expectedVersion: same.version,
      );
      final typed = (await orders.orderById(_ws, saved.orderId)).draft!.lines.single;
      expect((typed.unitPrice, typed.price?.source), ('48', LinePriceSource.manual));
    });

    test('twelve at 45 on an accepted quote stay 540 on its order after the price moved and the lines were reordered', () async {
      sources.deal = _deal(price: 4500);
      final quote = await quotes.saveDraft(
        _ws,
        input: QuoteDraftInput(subjectId: 'c-1', lines: const [_mugs, _delivery], issuedOn: _today),
      );
      await quotes.send(_ws, quote.quoteId, revision: 1, version: quote.version);
      await quotes.recordDecision(
        _ws,
        quote.quoteId,
        QuoteDecisionInput(accepted: true, revision: 1, decidedOn: _today, source: 'email'),
      );
      sources.deal = null;
      final made = await orders.fromQuote(_ws, quote.quoteId);
      final draft = (await orders.orderById(_ws, made.orderId)).draft!;
      final saved = await orders.saveDraft(
        _ws,
        input: OrderDraftInput(
          subjectId: 'c-1',
          // moved up or down, a line leaves its number behind and is numbered again
          lines: [for (final l in draft.lines.reversed) l.withLineNo(null)],
          orderedOn: _today,
        ),
        orderId: made.orderId,
        expectedVersion: draft.draftVersion,
      );
      await orders.confirm(_ws, made.orderId, revision: 1, version: saved.version);
      final lines = (await orders.orderById(_ws, made.orderId)).current!.lines;
      expect([for (final l in lines) l.description], ['Delivery', 'Mugs']);
      final line = lines.last;
      expect((line.unitPrice, line.price?.source), ('45', LinePriceSource.negotiatedPrice));
      expect(num.parse(line.quantity) * num.parse(line.unitPrice), 540);
    });

    test('a price that moved is refused with both prices, and a new save takes it', () async {
      final saved = await orders.saveDraft(_ws, input: input(_mugs));
      sources.list = 5200;
      await expectLater(
        orders.confirm(_ws, saved.orderId, revision: 1, version: saved.version),
        throwsA(
          isA<OrderRefusal>()
              .having((r) => r.kind, 'kind', OrderRefusalKind.pricesChanged)
              .having((r) => r.missing, 'missing', ['line_1_unit_price:50:52']),
        ),
      );
      final draft = (await orders.orderById(_ws, saved.orderId)).draft!;
      expect(draft.lines.single.unitPrice, '50', reason: 'a refusal writes nothing');
      final again = await orders.saveDraft(
        _ws,
        input: input(draft.lines.single),
        orderId: saved.orderId,
        expectedVersion: draft.draftVersion,
      );
      await orders.confirm(_ws, saved.orderId, revision: 1, version: again.version);
      expect((await orders.orderById(_ws, saved.orderId)).current!.lines.single.unitPrice, '52');
    });

    group('an amendment', () {
      late String id;

      /// The lines of the open amendment, as price and source.
      Future<List<(String, LinePriceSource?)>> prices() async => [
        for (final l in (await orders.orderById(_ws, id)).draft!.lines) (l.unitPrice, l.price?.source),
      ];

      /// Saves the open amendment with its lines changed by [change].
      Future<void> save(List<StandaloneLine> Function(List<StandaloneLine> lines) change) async {
        final draft = (await orders.orderById(_ws, id)).draft!;
        await orders.saveDraft(
          _ws,
          input: OrderDraftInput(subjectId: 'c-1', lines: change(draft.lines), orderedOn: _today),
          orderId: id,
          expectedVersion: draft.draftVersion,
        );
      }

      /// Confirms the open revision.
      Future<void> confirm() async {
        final draft = (await orders.orderById(_ws, id)).draft!;
        await orders.confirm(_ws, id, revision: draft.revision, version: draft.draftVersion);
      }

      setUp(() async {
        final saved = await orders.saveDraft(
          _ws,
          input: OrderDraftInput(subjectId: 'c-1', lines: const [_mugs, _mugs], orderedOn: _today),
        );
        id = saved.orderId;
        await confirm();
        await orders.amend(_ws, id);
        sources.list = 5200;
      });

      test('keeps each confirmed price, and prices a new line by the day', () async {
        await save((l) => [l[0].copyWith(quantity: '20'), l[1], _mugs]);
        const kept = ('50', LinePriceSource.list);
        expect(await prices(), [kept, kept, ('52', LinePriceSource.list)]);
        final draft = (await orders.orderById(_ws, id)).draft!;
        expect(draft.acceptedLines, {draft.lines[0].lineId, draft.lines[1].lineId});
        await confirm();
        expect((await orders.orderById(_ws, id)).current!.lines.map((l) => l.unitPrice), ['50', '50', '52']);
      });

      test('a line priced again does not get its confirmed price back', () async {
        await save((l) => [l[0], l[1].copyWith(unitPrice: '52')]);
        await save((l) => [l[0], l[1].copyWith(quantity: '3')]);
        expect([for (final p in await prices()) p.$1], ['50', '52']);
        await save((l) => [l[0], l[1].copyWith(unitPrice: '50')]);
        expect([for (final p in await prices()) p.$1], ['50', '52'], reason: 'a claim of the old price is overwritten');
        sources.list = 5500;
        await expectLater(
          confirm(),
          throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', ['line_2_unit_price:52:55'])),
        );
        await save((l) => l);
        await confirm();
        expect((await orders.orderById(_ws, id)).current!.lines.map((l) => l.unitPrice), ['50', '55']);
      });

      test('another unit takes the price of the day, and a line taken out and sent again is a new one', () async {
        final first = (await orders.orderById(_ws, id)).draft!.lines.first;
        await save((l) => [l[0].copyWith(unit: (code: 'box', label: 'box', un: '')), l[1]]);
        expect([for (final p in await prices()) p.$1], ['312', '50']);
        await save((l) => [l[1]]);
        await save((l) => [first, ...l]);
        expect([for (final p in await prices()) p.$1], ['52', '50']);
      });
    });

    test('a quote is not sent at a price that moved', () async {
      final saved = await quotes.saveDraft(_ws, input: QuoteDraftInput(subjectId: 'c-1', lines: const [_mugs], issuedOn: _today));
      sources.promo = 4200;
      await expectLater(
        quotes.send(_ws, saved.quoteId, revision: 1, version: saved.version),
        throwsA(isA<QuoteRefusal>().having((r) => r.missing, 'missing', ['line_1_unit_price:50:42'])),
      );
      expect((await quotes.quote(_ws, saved.quoteId)).status, QuoteStatus.draft);
    });
  });

  test('the Demo answers from the open space\'s own catalogue', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    final workspace = (await container.read(currentWorkspaceProvider.future))!;
    // the answer depends on what the space has on, as on the server
    await container.read(enabledFeaturesProvider.future);
    final answer = await container.read(linePriceReaderProvider).linePrice(
      workspace.id,
      const LinePriceQuestion(itemId: 'demo-item-mugs', unit: 'box'),
    );
    expect((answer.unitPrice, answer.price.source), ('53.4', LinePriceSource.list), reason: 'six mugs at 8.90');
  });
}
