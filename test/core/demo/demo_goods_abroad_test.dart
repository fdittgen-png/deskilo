// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Goods that cross a border in the Demo, through the pages: what is missing is said before an order is confirmed, what a
// person supplies is kept where it belongs, and no document the Demo starts with is stopped by the rule.
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_goods_abroad.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/e_invoice_identity.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/invoice_factur_x_xml.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/my_invoices_list.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/country_lookup.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/real_async.dart';
import '../../helpers/replacing_overrides.dart';

const _ws = 'ws-1';
const _mugs = StandaloneLine(
  description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50',
  supply: 'goods', itemId: 'demo-item-mugs',
);

const _cable = StandaloneLine(
  description: 'Cable', quantity: '2', unitCode: 'm', unitLabel: 'm', unEceCode: 'MTR', unitPrice: '1.35',
  supply: 'goods', itemId: 'demo-item-cable',
);

/// The Demo with one more customer in [country] who has an address in Berlin.
class _Bench {
  _Bench({String country = 'FR'}) {
    customers
      ..seed(_ws, BillingParty(
        subjectId: _customer, revision: 1,
        draft: BillingPartyDraft(company: 'Quai Nord', street: '1 quai', city: 'Pezenas', countryCode: country),
      ))
      ..addresses.seed(_ws, const CustomerAddress(
        id: 'a-berlin', subjectId: _customer,
        draft: CustomerAddressDraft(label: 'Berlin', street: 'Hafenweg 3', city: 'Berlin', countryCode: 'DE'),
      ));
  }

  static const _customer = 'c-quai';
  final fixture = DemoFixture.build();
  late final customers = fixture.stores.home.billingCustomers;
  late final orders = demoCustomerOrders(fixture, DemoSpaceKey.home);

  /// A draft order of [subject] for goods, delivered to the address [to] or handed over at the counter.
  Future<OrderSaved> order({String subject = _customer, String? to, StandaloneLine line = _mugs}) => orders.saveDraft(
    _ws,
    input: OrderDraftInput(
      subjectId: subject,
      lines: [line],
      header: CustomerOrderHeader({
        'delivery_mode': to == null ? 'counter' : 'delivered',
        if (to != null) 'addresses': {'delivery': {'address_id': to}},
      }),
    ),
  );

  Future<void> open(WidgetTester tester, String orderId) => show(tester, CustomerOrderScreen(orderId: orderId));

  /// Shows [page] over the Demo, to somebody who holds [rights] when they are given.
  Future<void> show(WidgetTester tester, Widget page, {Set<WorkspacePermission>? rights}) async {
    await tester.binding.setSurfaceSize(const Size(900, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester, page, overrides: replacingOverrides(demoOverrides(fixture), [
      if (rights != null) myPermissionsProvider.overrideWithValue(rights),
    ]));
    await tester.pumpAndSettle();
  }

  /// Gives the customer France with the notice's button.
  Future<void> giveFrance(WidgetTester tester) async {
    await _press(tester, 'goods-abroad-customer-country');
    await pickInCountryLookup(tester, const ValueKey('goods-abroad-country'), 'France', 'FR');
    await _press(tester, 'goods-abroad-country-submit');
  }

  /// The id of the invoice of an order that went to Berlin, whose home VAT was confirmed.
  Future<String> invoiceToBerlin() async {
    final saved = await order(to: 'a-berlin');
    await demoGoodsAbroadOf(fixture, DemoSpaceKey.home).sayHomeVat(
      (workspaceId: _ws, subjectId: _customer, isOrder: true, id: saved.orderId),
      from: 'FR', to: 'DE', sender: GoodsSender.business, reason: 'Fair in Berlin',
    );
    await confirm(saved);
    fixture.space(DemoSpaceKey.home).money.standaloneInvoiceCommands
      ..goodsOnDelivery = (() => true)
      ..goods ??= DemoStockLedger(_ws, DemoStockConfigCommands(_ws), null, null, DemoUnitConversions());
    final prep = await orders.prepareInvoice(_ws, saved.orderId, serviceDate: fixture.seededAt, dueOn: fixture.seededAt);
    expect(prep.missing, isEmpty);
    return (await orders.invoice(_ws, saved.orderId, draftRevision: prep.draftRevision, requestId: 'berlin')).invoiceId;
  }

  /// The free invoice of goods for the customer, saved as a draft in a Demo where nothing else was opened.
  Future<({StandaloneInvoiceCommands commands, StandaloneSaved saved})> freeInvoice() async {
    final commands = fixture.space(DemoSpaceKey.home).money.standaloneInvoiceCommands;
    final saved = await commands.saveDraft(
      workspaceId: _ws,
      draft: StandaloneDraft(
        subjectMemberId: _customer,
        serviceDate: fixture.seededAt,
        dueOn: fixture.seededAt.add(const Duration(days: 30)),
        lines: const [_mugs],
      ),
    );
    return (commands: commands, saved: saved);
  }

  /// A quote of mugs for the customer, delivered to the address [to], or handed over where the business is.
  Future<QuoteSaved> quote({String? to}) => fixture.stores.home.customerQuotes.saveDraft(
    _ws,
    input: QuoteDraftInput(
      subjectId: _customer,
      lines: const [_mugs],
      header: to == null ? const QuoteHeader() : QuoteHeader(
        handover: DocumentHandover.of({'delivery_mode': 'delivered', 'addresses': {'delivery': {'address_id': to}}}),
      ),
    ),
  );

  /// Records that the customer accepted the quote [q], which was sent.
  Future<void> accept(QuoteSaved q) => fixture.stores.home.customerQuotes.recordDecision(_ws, q.quoteId, QuoteDecisionInput(
    accepted: true, revision: q.revision, decidedOn: DateUtils.dateOnly(fixture.seededAt), source: 'verbal',
  ));

  Future<OrderConfirmed> confirm(OrderSaved o) =>
      orders.confirm(_ws, o.orderId, revision: o.revision, version: o.version);
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Taps the control [key] and waits until the page stands still.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.tap(_key(key).last); // the page behind a sheet may show the same control
  await tester.pumpAndSettle();
}

/// The refusal that names [fact].
Matcher _refuses(String fact) => throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', contains(fact)));

void main() {
  testWidgets('goods of a home customer that go abroad wait until somebody says that the home VAT is right', (tester) async {
    final bench = _Bench();
    final order = await bench.order(to: 'a-berlin');
    await expectLater(bench.confirm(order), _refuses('line_1_goods_home_vat'));
    await bench.open(tester, order.orderId);
    expect(_key('goods-abroad-title'), findsOneWidget);
    await tester.tap(_key('goods-abroad-home-vat-FR-DE'));
    await tester.pumpAndSettle();
    await tester.tap(_key('goods-abroad-sender'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A carrier we ordered').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: _key('goods-abroad-reason'), matching: find.byType(EditableText)), 'Fair in Berlin');
    await tester.tap(_key('goods-abroad-home-vat-submit'));
    await tester.pumpAndSettle();
    expect(_key('goods-abroad-home-vat-FR-DE'), findsNothing);
    expect(find.textContaining('Fair in Berlin'), findsOneWidget);
    await bench.confirm(order);
    expect((await bench.orders.orderById(_ws, order.orderId)).status, OrderStatus.confirmed);
  });

  testWidgets('a customer without a country is asked once, and the next order does not ask', (tester) async {
    final bench = _Bench(country: '');
    final first = await bench.order();
    await expectLater(bench.confirm(first), _refuses('goods_customer_country'));
    await bench.open(tester, first.orderId);
    await tester.tap(_key('goods-abroad-customer-country'));
    await tester.pumpAndSettle();
    await pickInCountryLookup(tester, const ValueKey('goods-abroad-country'), 'France', 'FR');
    await tester.tap(_key('goods-abroad-country-submit'));
    await tester.pumpAndSettle();
    expect(_key('goods-abroad'), findsNothing);
    expect(bench.customers.of(_ws).last.draft.countryCode, 'FR');
    await bench.confirm(first);
    await bench.confirm(await bench.order());
  });

  testWidgets('a person with an own profile is not changed by the business and adds the country themselves', (tester) async {
    final bench = _Bench();
    final billed = {for (final c in bench.customers.of(_ws)) c.subjectId};
    final profiles = bench.fixture.profiles.profiles;
    final person = bench.fixture.workspaces.otherMembers.lastWhere(
      (m) => !m.isManaged && m.workspaceId == _ws && !billed.contains(m.id) && profiles.any((p) => p.id == m.userId),
    );
    final at = profiles.indexWhere((p) => p.id == person.userId);
    profiles[at] = profiles[at].copyWith(countryCode: '');
    final order = await bench.order(subject: person.id);
    await bench.open(tester, order.orderId);
    expect(_key('goods-abroad-person-adds'), findsOneWidget);
    expect(_key('goods-abroad-customer-country'), findsNothing);
    await expectLater(
      demoGoodsAbroadOf(bench.fixture, DemoSpaceKey.home)
          .giveCountry((workspaceId: _ws, subjectId: person.id, isOrder: true, id: order.orderId), 'FR'),
      throwsA(anything),
    );
    expect(profiles[at].countryCode, '');
  });

  testWidgets('the invoice being written asks for the country beside what the check finds, and is checked again', (tester) async {
    final bench = _Bench(country: '');
    final (:commands, :saved) = await bench.freeInvoice();
    await bench.show(tester, StandaloneInvoiceScreen(projectDraft: {
      'draft_id': saved.draftId, 'revision': saved.revision, 'lines': [for (final l in saved.lines) l.toWire()],
      'customer': _Bench._customer, 'day': isoDay(bench.fixture.seededAt), 'due': null, 'reference': '', 'order': '',
    }));
    await _press(tester, 'standalone-check');
    expect(find.textContaining('the customer’s country'), findsOneWidget);
    await bench.giveFrance(tester);
    // nobody pressed Check a second time
    expect(find.textContaining('the customer’s country'), findsNothing);
    expect(_key('goods-abroad'), findsNothing);
    final again = await commands.preview(workspaceId: _ws, draftId: saved.draftId, revision: saved.revision + 2);
    expect(again.missing, isNot(contains('goods_customer_country')));
  });

  testWidgets('the sheet that invoices an order asks for the country, and checks the invoice again', (tester) async {
    final bench = _Bench(country: '');
    // no mugs: the Demo delivers a part of every confirmed order of those
    final saved = await bench.order(line: _cable);
    // an order that was confirmed before anybody asked where its goods go
    final abroad = bench.orders.abroad;
    bench.orders.abroad = null;
    await bench.confirm(saved);
    bench.orders.abroad = abroad;
    await bench.open(tester, saved.orderId);
    // where its goods are still to deliver, invoicing stands behind More
    if (_key('order-invoice').evaluate().isEmpty) await _press(tester, 'order-more');
    await _press(tester, 'order-invoice');
    await _press(tester, 'order-invoice-check');
    expect(find.textContaining('the customer’s country'), findsWidgets);
    await bench.giveFrance(tester);
    expect(find.textContaining('the customer’s country'), findsNothing);
    expect(_key('goods-abroad'), findsNothing);
  });

  testWidgets('the sheet that invoices a quote asks for the country, and checks the invoice again', (tester) async {
    final bench = _Bench(country: '');
    final quotes = bench.fixture.stores.home.customerQuotes;
    final saved = await bench.quote();
    // a quote that was sent before anybody asked where its goods go
    final abroad = quotes.abroad;
    quotes.abroad = null;
    await quotes.send(_ws, saved.quoteId, revision: saved.revision, version: saved.version);
    await bench.accept(saved);
    quotes.abroad = abroad;
    await bench.show(tester, CustomerQuoteScreen(quoteId: saved.quoteId));
    if (_key('quote-convert').evaluate().isEmpty) await _press(tester, 'quote-more');
    await _press(tester, 'quote-convert');
    await _press(tester, 'quote-convert-check');
    expect(find.textContaining('the customer’s country'), findsWidgets);
    await bench.giveFrance(tester);
    expect(find.textContaining('the customer’s country'), findsNothing);
    expect(_key('goods-abroad'), findsNothing);
  });

  testWidgets('the invoice page names who confirmed the home VAT, only to who issues invoices or sees the finances', (tester) async {
    final bench = _Bench();
    final invoiceId = await bench.invoiceToBerlin();
    for (final (rights, lines) in [
      ({WorkspacePermission.issueInvoices}, findsOneWidget),
      ({WorkspacePermission.viewFinances}, findsOneWidget),
      ({WorkspacePermission.viewDirectory}, findsNothing),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await bench.show(tester, InvoicePage(invoiceId: invoiceId), rights: rights);
      expect(_key('invoice-page-$invoiceId'), findsOneWidget);
      expect(find.textContaining('Fair in Berlin'), lines, reason: '$rights');
    }
  });

  testWidgets('neither the print nor the e-invoice says why the home VAT is right or who said it', (tester) async {
    final bench = _Bench();
    final id = await bench.invoiceToBerlin();
    final invoice = bench.fixture.space(DemoSpaceKey.home).money.invoices.firstWhere((i) => i.id == id);
    final said = (await demoGoodsAbroadOf(bench.fixture, DemoSpaceKey.home).saidOnInvoice(_ws, id)).single;
    expect(said.by, isNotEmpty);
    final made = <String, String>{};
    await bench.show(tester, Consumer(builder: (context, ref, _) {
      final workspace = ref.watch(currentWorkspaceProvider).value;
      return TextButton(
        key: const ValueKey('go'),
        onPressed: workspace == null ? null : () async {
          final pdf = await buildInvoicePdfFile(context, invoice,
              InvoicePdfFileOptions(reference: ActiveTaxReference.current, workspace: workspace));
          made['print'] = pdfPageLines(Uint8List.fromList(pdf.bytes)).join(' ');
          made['e-invoice'] = await facturXmlOf(ref, invoice,
              seller: sellerOf(invoice, workspace), buyer: buyerOf(invoice, workspace),
              iban: workspaceIban(workspace), reference: ActiveTaxReference.current);
        },
        child: const Text('go'),
      );
    }));
    await tester.runAsync(() async {
      await tester.tap(_key('go'));
      await untilReal(() => made.length == 2, what: 'the print and the e-invoice');
    });
    for (final MapEntry(key: document, value: text) in made.entries) {
      expect(text, contains(invoice.number), reason: document);
      expect(text, contains('Mugs'), reason: document);
      expect(text, isNot(contains('Fair in Berlin')), reason: document);
      expect(text, isNot(contains(said.by)), reason: document);
    }
  });

  testWidgets('the customer\'s own list of invoices never says who confirmed the home VAT', (tester) async {
    final bench = _Bench();
    final id = await bench.invoiceToBerlin();
    final number = bench.fixture.space(DemoSpaceKey.home).money.invoices.firstWhere((i) => i.id == id).number;
    await bench.show(tester, const Scaffold(body: MyInvoicesTable(memberId: _Bench._customer)));
    expect(find.textContaining(number), findsWidgets);
    expect(find.textContaining('Fair in Berlin'), findsNothing);
  });

  for (final (rights, button) in [
    ({WorkspacePermission.viewFinances}, findsNothing),
    ({WorkspacePermission.viewFinances, WorkspacePermission.issueInvoices}, findsOneWidget),
  ]) {
    final may = button == findsOneWidget ? 'may' : 'may not';
    testWidgets('who $may issue invoices reads on the order what is missing, and only who may has the button', (tester) async {
      final bench = _Bench();
      final order = await bench.order(to: 'a-berlin');
      await bench.show(tester, CustomerOrderScreen(orderId: order.orderId), rights: rights);
      expect(_key('goods-abroad-title'), findsOneWidget);
      expect(_key('goods-abroad-home-vat-FR-DE'), button);
    });
  }

  testWidgets('goods that a customer abroad takes along ask for the home VAT, as on the server', (tester) async {
    final bench = _Bench(country: 'DE');
    await expectLater(bench.confirm(await bench.order()), _refuses('line_1_goods_home_vat'));
  });

  for (final (country, fact) in const [('', 'goods_customer_country'), ('DE', 'line_1_goods_cross_border')]) {
    test('a free invoice of goods asks about its customer in "$country" whatever was opened before', () async {
      final (:commands, :saved) = await _Bench(country: country).freeInvoice();
      final preview = await commands.preview(workspaceId: _ws, draftId: saved.draftId, revision: saved.revision);
      expect(preview.missing, contains(fact));
      await expectLater(
        commands.issue(workspaceId: _ws, draftId: saved.draftId, revision: saved.revision, requestId: 'free'),
        throwsA(isA<PostgrestException>().having((e) => '${e.details}', 'details', contains(fact))),
      );
    });
  }

  test('only who issues invoices or sees the finances reads who said it, and a stranger to the invoice reads nothing', () async {
    final bench = _Bench();
    final id = await bench.invoiceToBerlin();
    final twin = demoGoodsAbroadOf(bench.fixture, DemoSpaceKey.home);
    final said = (await twin.saidOnInvoice(_ws, id)).single;
    expect((said.from, said.to, said.sender, said.reason), ('FR', 'DE', GoodsSender.business, 'Fair in Berlin'));
    expect(await twin.saidOnInvoice(_ws, 'another-invoice'), isEmpty);
    final noCountry = demoGoodsAbroadOf(_Bench(country: '').fixture, DemoSpaceKey.home);
    expect((await noCountry.facts(_ws, _Bench._customer))!.ofFreeInvoice().lines.single.answer, GoodsAbroadAnswer.customerCountry);
    bench.fixture.becomePersona(DemoPersona.member);
    await expectLater(twin.saidOnInvoice(_ws, id), throwsA(isA<PostgrestException>()));
    await expectLater(twin.facts(_ws, _Bench._customer), throwsA(isA<PostgrestException>()));
  });

  test('what was said on a quote holds for its order', () async {
    final bench = _Bench();
    final orders = bench.orders, quotes = bench.fixture.stores.home.customerQuotes;
    final saved = await bench.quote(to: 'a-berlin');
    Future<void> send() => quotes.send(_ws, saved.quoteId, revision: saved.revision, version: saved.version);
    await expectLater(send(), throwsA(isA<QuoteRefusal>().having((r) => r.missing, 'missing', contains('line_1_goods_home_vat'))));
    await demoGoodsAbroadOf(bench.fixture, DemoSpaceKey.home).sayHomeVat(
      (workspaceId: _ws, subjectId: _Bench._customer, isOrder: false, id: saved.quoteId),
      from: 'FR', to: 'DE', sender: GoodsSender.business, reason: 'Said on the quote',
    );
    await send();
    await bench.accept(saved);
    final order = await orders.orderById(_ws, (await orders.fromQuote(_ws, saved.quoteId)).orderId);
    expect(order.revisions.last.goodsAbroad!.said.single.reason, 'Said on the quote');
    await orders.confirm(_ws, order.id, revision: order.revisions.last.revision, version: order.revisions.last.draftVersion);
    expect((await orders.orderById(_ws, order.id)).status, OrderStatus.confirmed);
  });

  test('of all quotes and orders the Demo starts with only its example of a missing fact is stopped', () async {
    final fixture = DemoFixture.build();
    final stopped = <String>[];
    var goods = 0;
    for (final key in DemoSpaceKey.values) {
      final orders = demoCustomerOrders(fixture, key);
      for (final o in (await orders.orders(key.id)).orders) {
        for (final r in o.revisions) {
          if (r.goodsAbroad != null) goods++;
          if (r.goodsAbroad case final GoodsAbroad a when !a.ok) {
            stopped.add('${key.name} order ${o.reference ?? o.id} ${o.subjectId} ${{for (final l in a.lines) '${l.from}-${l.to} ${l.answer.word}'}}');
          }
        }
      }
      for (final q in (await fixture.stores.at(key).customerQuotes.quotes(key.id))) {
        for (final r in q.revisions) {
          if (r.goodsAbroad != null) goods++;
          if (r.goodsAbroad case final GoodsAbroad a when !a.ok) {
            stopped.add('${key.name} quote ${q.reference} ${q.subjectId} ${{for (final l in a.lines) '${l.from}-${l.to} ${l.answer.word}'}}');
          }
        }
      }
    }
    expect(goods, greaterThan(2));
    expect(stopped.single, allOf(startsWith('home quote '), endsWith('demo-customer-nordlicht {FR-DE sender}')));
  });
}
