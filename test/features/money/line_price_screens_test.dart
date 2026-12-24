// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The configured price of a line as an issuer sees it: the editor says where the price comes from with the list price
// and the percentage, a typed price says so and stays until it is reset, a price that cannot be read or is not there is
// said, and nothing is confirmed or sent at a price nobody saw.
import 'dart:async';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/standalone/goods_unit_field.dart';
import 'package:deskilo/features/money/presentation/standalone/line_pricing.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/line_price_provider.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/open_line.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// A server whose answer the test sets: the price, none, or no answer at all.
class _Prices implements LinePriceReader {
  ConfiguredLinePrice answer = _less;
  bool down = false;
  final asked = <LinePriceQuestion>[];

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async {
    asked.add(question);
    if (down) throw StateError('unreached');
    return answer;
  }
}

/// 45 instead of 50: ten percent agreed with the customer.
final _less = ConfiguredLinePrice(
  unitPrice: '45',
  price: LinePrice(
    LinePriceSource.negotiatedDiscount,
    listUnitPrice: '50',
    discountPercent: '10',
    agreedFrom: DateTime(2026, 3),
  ),
);
const _list = ConfiguredLinePrice(unitPrice: '52', price: LinePrice(LinePriceSource.list, listUnitPrice: '52'));
const _nothing = ConfiguredLinePrice(price: LinePrice.none);

const _mugs = StandaloneLine(
  description: 'Mugs',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '45',
  itemId: 'item-mugs',
  supply: 'goods',
  price: LinePrice.none,
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

typedef _Setup = ({
  FakeCustomerOrderRepository orders,
  FakeCustomerQuoteRepository quotes,
  _Prices prices,
  String workspaceId,
});

/// Opens [screen] with a draft order-1 and a draft quote-1, each of twelve mugs at the configured 45.
/// [before] runs on them before the screen reads them.
Future<_Setup> _open(
  WidgetTester tester,
  Widget screen, {
  Future<void> Function(String workspaceId, FakeCustomerOrderRepository orders, _Prices prices)? before,
}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final prices = _Prices();
  final day = DateTime(2026, 11, 21);
  final orders = FakeCustomerOrderRepository(clock: () => day)..linePrices = prices;
  final quotes = FakeCustomerQuoteRepository(clock: () => day)..linePrices = prices;
  final customers = FakeBillingCustomerRepository();
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => screen),
        GoRoute(path: '/money/:rest(.*)', builder: (_, _) => const Scaffold(body: Text('left'))),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      customerQuoteRepositoryProvider.overrideWithValue(quotes),
      linePriceReaderProvider.overrideWithValue(prices),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  customers.seed(workspaceId, _lumi);
  await orders.saveDraft(workspaceId, input: OrderDraftInput(subjectId: 'c-1', lines: const [_mugs], orderedOn: day));
  await quotes.saveDraft(workspaceId, input: QuoteDraftInput(subjectId: 'c-1', lines: const [_mugs], issuedOn: day));
  await before?.call(workspaceId, orders, prices);
  container
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')))
    ..invalidate(customerQuoteProvider((workspaceId: workspaceId, quoteId: 'quote-1')));
  await _settle(tester);
  prices.asked.clear();
  return (orders: orders, quotes: quotes, prices: prices, workspaceId: workspaceId);
}

Finder _within(String key, Type type) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(type));

final _reset = find.byKey(const ValueKey('standalone-line-0-price-reset'));
final _problem = find.byKey(const ValueKey('standalone-line-0-price-problem'));

TextEditingController _price(WidgetTester tester) =>
    tester.widget<TextField>(_within('standalone-line-0-price', TextField)).controller!;

/// The words of the fact [key] in the line's facts area.
String _fact(WidgetTester tester, String key) => tester.widget<Text>(_within(key, Text)).data!;

AppFormat _format(WidgetTester tester) => appFormatOf(tester.element(find.byType(Scaffold).first));

/// The fact of the ten percent.
String _lessText(WidgetTester tester) {
  final f = _format(tester);
  return _en.linePriceLessPercent(_en.linePriceNegotiatedDiscount, f.money(5000), f.ratePercent(10));
}

/// What a tap on the fact of the ten percent explains.
String _why(WidgetTester tester) {
  final f = _format(tester);
  return [
    _en.linePriceWhyUsed(f.money(4500)),
    _en.linePriceWhyList(f.money(5000)),
    _en.linePriceWhySince(f.calendarDay(DateTime(2026, 3))),
  ].join('\n');
}

/// Opens [container]'s goods line of [form] and has it sell the mugs, priced by [pricing].
Future<void> _sellMugs(ProviderContainer container, StandaloneLineForm form, LinePricing pricing) {
  form.sell(const InvoiceGoodsItem(id: 'item-mugs', name: 'Mugs', unit: 'piece'));
  final words = (workspaceId: 'ws-1', locale: 'en', labelOf: (LineUnit u) => u.code, pricing: pricing);
  return startGoodsLine(container, form, 'item-mugs', words, done: () {});
}

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String field, String text) async {
  await tester.enterText(_within(field, TextField), text);
  await _settle(tester);
}

void main() {
  for (final kind in ['order', 'quote']) {
    group('the $kind editor', () {
      final source = '$kind-line-0-price-source';
      final said = find.byKey(ValueKey('$kind-said'));
      final Widget screen = kind == 'order'
          ? const CustomerOrderEditorScreen(orderId: 'order-1')
          : const CustomerQuoteEditorScreen(quoteId: 'quote-1');
      final finish = find.byKey(ValueKey(kind == 'order' ? 'order-confirm-now' : 'quote-send-now'));

      /// The draft as the server holds it.
      Future<StandaloneLine> stored(_Setup s) async => kind == 'order'
          ? (await s.orders.orderById(s.workspaceId, 'order-1')).draft!.lines.single
          : (await s.quotes.quote(s.workspaceId, 'quote-1')).draft!.lines.single;

      testWidgets('says the discount with its list price; a typed price says so, survives a quantity edit, and is reset', (
        tester,
      ) async {
        final setup = await _open(tester, screen);
        await openLine(tester, 0);
        expect(_fact(tester, source), _lessText(tester));
        expect(_reset, findsNothing);
        expect(find.text(_why(tester)), findsNothing);
        final asked = setup.prices.asked.length;
        await _tap(tester, find.byKey(ValueKey(source)));
        expect(find.text(_why(tester)), findsOneWidget);
        expect(setup.prices.asked, hasLength(asked), reason: 'the line says it itself: nothing is asked again');

        await _type(tester, 'standalone-line-0-price', '47');
        expect(_fact(tester, source), _en.linePriceManual);
        expect(_within(source, InkWell), findsNothing, reason: 'a typed price has nothing to explain');
        await _type(tester, 'standalone-line-0-quantity', '20');
        expect(_price(tester).text, '47');
        await _tap(tester, find.byKey(ValueKey('$kind-save-draft')));
        final kept = await stored(setup);
        expect((kept.quantity, kept.unitPrice, kept.price?.source), ('20', '47', LinePriceSource.manual));

        await _tap(tester, _reset);
        expect(num.parse(_price(tester).text), 45);
        expect(_fact(tester, source), _lessText(tester));
        expect(_reset, findsNothing);
        expect(setup.prices.asked.last.memberId, 'c-1');
        await _tap(tester, find.byKey(ValueKey('$kind-save-draft')));
        expect((await stored(setup)).price?.source, LinePriceSource.negotiatedDiscount);
      });

      testWidgets('keeps the typed price when the configured one is unread or missing, and says which', (tester) async {
        final setup = await _open(tester, screen);
        await openLine(tester, 0);
        await _type(tester, 'standalone-line-0-price', '47');
        setup.prices.down = true;
        await _tap(tester, _reset);
        expect((_price(tester).text, tester.widget<Text>(_problem).data), ('47', _en.linePriceUnread));

        setup.prices
          ..down = false
          ..answer = _nothing;
        await _tap(tester, _reset);
        expect((_price(tester).text, tester.widget<Text>(_problem).data), ('47', _en.linePriceNothingToTake));

        setup.prices.answer = _less;
        await _tap(tester, _reset);
        expect(num.parse(_price(tester).text), 45);
        expect(_problem, findsNothing);
      });

      testWidgets('goes no further while the save took a price nobody saw; the next press does', (tester) async {
        final setup = await _open(tester, screen);
        await openLine(tester, 0);
        setup.prices.answer = _list;
        await _tap(tester, finish);
        final f = _format(tester);
        expect(
          tester.widget<Text>(said).data,
          _en.linePricesTaken(_en.linePriceMoved('1', f.money(4500), f.money(5200))),
        );
        expect(num.parse(_price(tester).text), 52);
        expect(_fact(tester, source), _en.linePriceList);
        expect((await stored(setup)).unitPrice, '52', reason: 'still a draft');

        await _tap(tester, finish);
        expect(find.text('left'), findsOneWidget);
      });
    });
  }

  testWidgets("the order's page names the source, and a refused confirmation both prices", (tester) async {
    final setup = await _open(tester, const CustomerOrderScreen(orderId: 'order-1'));
    expect(_fact(tester, 'order-line-0-price-source'), _lessText(tester));
    await _tap(tester, find.byKey(const ValueKey('order-line-0-price-source')));
    expect(find.text(_why(tester)), findsOneWidget);
    setup.prices.answer = _list;
    final f = _format(tester);
    await _tap(tester, find.byKey(const ValueKey('order-confirm')));
    final moved = _en.linePriceMoved('1', f.money(4500), f.money(5200));
    expect(find.text(_en.linePricesChangedRefusal(moved)), findsOneWidget);
    expect((await setup.orders.orderById(setup.workspaceId, 'order-1')).draft, isNotNull);
  });

  testWidgets("the quote's page names the source of a sent revision too", (tester) async {
    final setup = await _open(tester, const CustomerQuoteScreen(quoteId: 'quote-1'));
    expect(_fact(tester, 'quote-line-0-price-source'), _lessText(tester));
    final draft = (await setup.quotes.quote(setup.workspaceId, 'quote-1')).draft!;
    await setup.quotes.send(setup.workspaceId, 'quote-1', revision: draft.revision, version: draft.draftVersion);
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(
      customerQuoteProvider((workspaceId: setup.workspaceId, quoteId: 'quote-1')),
    );
    await _settle(tester);
    expect((await setup.quotes.quote(setup.workspaceId, 'quote-1')).draft, isNull);
    expect(_fact(tester, 'quote-line-0-price-source'), _lessText(tester));
  });

  testWidgets('an amendment keeps the confirmed price until the configured one is asked for', (tester) async {
    final setup = await _open(
      tester,
      const CustomerOrderEditorScreen(orderId: 'order-1'),
      before: (workspaceId, orders, prices) async {
        final draft = (await orders.orderById(workspaceId, 'order-1')).draft!;
        await orders.confirm(workspaceId, 'order-1', revision: 1, version: draft.draftVersion);
        await orders.amend(workspaceId, 'order-1');
        prices.answer = _list;
      },
    );
    await openLine(tester, 0);
    Future<StandaloneLine> stored() async =>
        (await setup.orders.orderById(setup.workspaceId, 'order-1')).draft!.lines.single;
    final save = find.byKey(const ValueKey('order-save-draft'));
    final said = find.byKey(const ValueKey('order-said'));

    await tester.enterText(_within('standalone-line-0-quantity', TextField), '20');
    await _tap(tester, save);
    expect(tester.widget<Text>(said).data, _en.quoteDraftSaved, reason: 'no price changed');
    expect(num.parse(_price(tester).text), 45);
    expect(((await stored()).quantity, (await stored()).unitPrice), ('20', '45'));

    await _tap(tester, _reset);
    expect(num.parse(_price(tester).text), 52);
    expect(_reset, findsNothing, reason: 'the line has the configured price now');
    await _tap(tester, save);
    await _tap(tester, save);
    expect(tester.widget<Text>(said).data, _en.quoteDraftSaved);
    final line = await stored();
    expect((num.parse(line.unitPrice), line.price?.source), (52, LinePriceSource.list));
    expect(num.parse(_price(tester).text), 52);
  });

  group('the questions', () {
    late PricedDocument document;
    late List<Completer<ConfiguredLinePrice>> open;
    late LinePricing pricing;
    late List<LinePriceQuestion> asked;

    setUp(() {
      document = (memberId: 'c-1', onDate: DateTime(2026, 11, 21), currency: null, discount: null);
      open = [];
      asked = [];
      pricing = LinePricing(
        read: (q) {
          asked.add(q);
          return (open..add(Completer())).last.future;
        },
        document: () => document,
        format: () => const AppFormat(locale: 'en', currencyCode: 'EUR'),
        currency: 'EUR',
        changed: () {},
      );
    });

    StandaloneLineForm form(LinePrice price, {String? id}) {
      final f = StandaloneLineForm(from: _mugs.withPrice(price).withLineId(id));
      addTearDown(f.dispose);
      acceptPrices([f], const {'accepted'});
      return f;
    }

    test('a new customer, date or currency asks for each configured line, and for no typed or accepted one', () {
      final lines = [form(_less.price), form(LinePrice.manual), form(_less.price, id: 'accepted')];
      pricing.documentChanged(lines);
      expect(asked, isEmpty, reason: 'nothing changed');
      document = (memberId: 'c-2', onDate: document.onDate, currency: null, discount: null);
      pricing.documentChanged(lines);
      expect([for (final q in asked) q.memberId], ['c-2']);
      document = (memberId: 'c-2', onDate: DateTime(2026, 12), currency: 'USD', discount: null);
      pricing.documentChanged(lines);
      expect((asked.last.onDate, asked.last.currency), (DateTime(2026, 12), 'USD'));
      expect(asked, hasLength(2));
    });

    test('an accepted price comes back with the unit it was accepted for, until the configured one is taken', () async {
      final line = form(_less.price, id: 'accepted');
      final price = line.price.text;
      line.goodsUnit = (code: 'box', label: 'box', un: '');
      final box = pricing.ask(line);
      line.goodsUnit = (code: 'piece', label: 'pc', un: 'C62');
      await pricing.ask(line);
      expect(asked.map((q) => q.unit), ['box'], reason: 'the piece has its accepted price');
      open.single.complete(_list);
      await box;
      expect((line.price.text, line.priced?.source), (price, LinePriceSource.negotiatedDiscount));

      final none = pricing.ask(line, replace: true);
      open[1].complete(_nothing);
      await none;
      expect((line.price.text, line.priceProblem), (price, LinePriceProblem.nothingToTake));

      final taken = pricing.ask(line, replace: true);
      open[2].complete(_list);
      await taken;
      expect((num.parse(line.price.text), line.sellsAccepted), (52, false));
      document = (memberId: 'c-2', onDate: document.onDate, currency: null, discount: null);
      pricing.documentChanged([line]);
      expect(asked, hasLength(4), reason: 'it follows the document again');
    });

    test('in another currency the workspace amount leaves the field', () async {
      final line = form(_less.price);
      final done = pricing.ask(line);
      open.single.complete(_nothing);
      await done;
      expect((line.price.text, line.priced?.source), ('', LinePriceSource.none));
    });

    test('an answer that comes after a newer question, a typed price or the close is ignored', () async {
      final line = form(_less.price);
      final first = pricing.ask(line);
      final second = pricing.ask(line);
      open[1].complete(_list);
      await second;
      open[0].complete(_less);
      await first;
      expect(line.priced?.source, LinePriceSource.list);

      final third = pricing.ask(line);
      line
        ..price.text = '47'
        ..priceTyped();
      open[2].complete(_less);
      await third;
      expect((line.price.text, line.priced?.source), ('47', LinePriceSource.manual));

      final fourth = pricing.ask(line, replace: true);
      pricing.close();
      open[3].complete(_less);
      await fourth;
      expect(line.price.text, '47');
    });

    test('the units of a picked item that cannot be read are said under its price, and asked for again', () async {
      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [itemOrderUnitsProvider.overrideWith((ref, key) async => throw StateError('unreached'))],
      );
      addTearDown(container.dispose);
      final f = StandaloneLineForm();
      addTearDown(f.dispose);
      await _sellMugs(container, f, pricing);
      expect((f.priceProblem, f.price.text), (LinePriceProblem.unread, ''));
      expect(asked, isEmpty);

      final again = pricing.ask(f, replace: true);
      open.last.complete(_less);
      await again;
      expect((f.priceProblem, num.parse(f.price.text)), (null, 45));
    });

    test('a price typed before the item is chosen stays; another item replaces a configured one', () {
      const item = InvoiceGoodsItem(id: 'item-bowls', name: 'Bowls', unit: 'piece');
      final typed = StandaloneLineForm()..price.text = '7';
      addTearDown(typed.dispose);
      typed
        ..priceTyped()
        ..sell(item);
      expect((typed.price.text, typed.priced?.source), ('7', LinePriceSource.manual));
      final configured = form(_less.price)..sell(item);
      expect(configured.priced?.source, isNot(LinePriceSource.manual));
    });

    test('a save that cannot be read back is not taken for one that changed nothing', () {
      expect(pricing.afterSave(_en, [form(_less.price)], null), _en.linePricesUnchecked);
      expect(pricing.afterSave(_en, [form(LinePrice.manual)], null), isNull);
    });
  });
}
