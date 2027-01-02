// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery charges of the Demo's quotes and orders, through its own composition: the freight that comes by itself
// when a draft is saved, when it goes again, and the refusals the server has for a charge a person typed.
import 'package:deskilo/core/demo/data/demo_document_charges.dart';
import 'package:deskilo/core/demo/data/fake_sales_policies.dart';
import 'package:deskilo/core/demo/data/money/standalone/demo_charge_facts.dart';
import 'package:deskilo/core/demo/data/quotes/demo_quote_deposits.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/charge_code.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/order_report.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/charge_code_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/replacing_overrides.dart';

const _lumi = 'demo-customer-lumi';
const _space = demoFirstSpaceId;

/// Goods to deliver, [quantity] at 10.00 each.
StandaloneLine _mugs({String quantity = '2', String? itemId}) => StandaloneLine(
  description: 'Mug',
  quantity: quantity,
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  supply: 'goods',
  itemId: itemId,
);

/// Packing somebody typed.
const _packing = StandaloneLine(
  description: 'Packing',
  quantity: '1',
  unitCode: 'flat',
  unitLabel: 'flat',
  unEceCode: 'LS',
  unitPrice: '5',
  charge: DocumentCharge(code: 'PACKING', auto: false, group: 'typed'),
);

/// The demo's codes with PACKING at a rate of its own, as [goesWith] says.
List<Override> _ownRate(ChargeGoesWith goesWith) => [
  chargeCodeRepositoryProvider.overrideWithValue(
    InMemoryChargeCodes([ChargeCode(id: 'charge-packing', revision: 1, code: 'PACKING', label: 'Packing', vatRateId: 'own', goesWith: goesWith)]),
  ),
];

void main() {
  test('what an invoice says of its charges, as the server decides it', () {
    StandaloneLine charge(ChargeGoesWith? goesWith) =>
        _packing.withCharge(DocumentCharge(code: 'PORT', auto: false, group: 'g', goesWith: goesWith));
    String? said(ChargeGoesWith? goesWith, List<StandaloneLine> beside) {
      final line = charge(goesWith);
      return demoChargeFact(line, [line, ...beside])?['with'] as String?;
    }

    expect(said(null, [_mugs()]), 'goods');
    expect(said(ChargeGoesWith.goods, [_mugs()]), 'goods');
    expect(said(ChargeGoesWith.service, [_mugs()]), 'service');
    expect(said(null, const []), 'service', reason: 'beside services alone');
    expect(demoChargeFact(_mugs(), [_mugs()]), isNull);

    Map<String, Object?> frozen(String supply, {String category = 'S', String? place, bool port = false, Object? deposit}) => {
      'vat_category': category,
      'commercial': {
        'supply': supply,
        'place_country': ?place,
        if (port) 'charge': {'code': 'PORT', 'with': 'goods'},
        'deposit': ?deposit,
      },
    };
    String settled(List<Map<String, Object?>> lines, [List<Map<String, Object?>> deposit = const []]) =>
        '${((demoChargesSettled(lines, deposit).last['commercial']! as Map)['charge'] as Map)['with']}';
    final port = frozen('general', port: true);
    final materials = frozen('goods', category: 'AE', place: 'BE');
    expect(settled([frozen('goods'), port]), 'goods');
    expect(settled([materials, port]), 'service', reason: 'materials of work abroad are no goods');
    expect(settled([materials, frozen('goods'), port]), 'goods');
    expect(settled([frozen('goods'), port], [frozen('goods', deposit: {'for': 'goods'})]), 'service', reason: 'an older deposit');
    expect(settled([frozen('goods'), port], [frozen('goods', deposit: {'for': 'goods', 'charges': 'goods'})]), 'goods');
  });

  test('a deposit counts a charge of the goods among them, and one of its own as a service', () {
    final goods = _mugs().withLineId('g');
    Map<String, Object?> frozen(String id, String supply, int gross) => {
      'vat_percent': 20,
      'vat_category': 'S',
      'commercial': {'line_id': id, 'supply': supply, 'amounts': {'gross_minor': '$gross'}},
    };
    List<(String, int, String?)> split(ChargeGoesWith goesWith) => [
      for (final p in demoDepositSplit(
        [frozen('g', 'goods', 12000), frozen('c', 'general', 1200)],
        [goods, _packing.withLineId('c').withCharge(DocumentCharge(code: 'PORT', auto: false, group: 'c', goesWith: goesWith))],
        3960,
      ))
        (p.kind, p.cents, p.sells),
    ];
    expect(split(ChargeGoesWith.goods), [('goods', 3960, 'goods')]);
    expect(split(ChargeGoesWith.service), [('goods', 3600, null), ('service', 360, null)]);
  });

  test('closing the rest leaves a charge its amount and gives it a rate that was delivered', () {
    StandaloneLine at(StandaloneLine line, String rate) => line.copyWith(vatRateId: () => rate);
    final own = at(_packing, 'gone').withCharge(const DocumentCharge(code: 'OWN', auto: false, group: 'o', goesWith: ChargeGoesWith.goods));
    final left = demoChargesReshared([at(_mugs(), 'stays'), at(_packing, 'gone'), own]);
    expect([for (final l in left) l.vatRateId], ['stays', 'stays', 'gone'], reason: 'a rate of its own is not shared');
    expect([for (final l in left) l.unitPrice], ['10', '5', '5']);
  });

  late ProviderContainer container;

  /// Opens the Demo with [changed] in place of its own answers.
  Future<void> open([List<Override> changed = const []]) async {
    container = ProviderContainer(overrides: replacingOverrides(demoOverrides(DemoFixture.build()), changed))
      ..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
  }

  /// Saves [lines] as an order of Atelier Lumi whose goods are delivered, with [more] in its header, over [had].
  Future<OrderRevision> save(List<StandaloneLine> lines, {Map<String, Object?> more = const {}, CustomerOrder? had}) async {
    final orders = container.read(customerOrderRepositoryProvider);
    final saved = await orders.saveDraft(
      _space,
      orderId: had?.id,
      expectedVersion: had?.draft?.draftVersion,
      input: OrderDraftInput(
        subjectId: _lumi,
        lines: lines,
        header: CustomerOrderHeader({DocumentHandover.modeKey: DeliveryMode.delivered.wire, ...more}),
      ),
    );
    return (await orders.orderById(_space, saved.orderId)).draft!;
  }

  /// The order last saved.
  Future<CustomerOrder> last() async =>
      (await container.read(customerOrderRepositoryProvider).orders(_space)).orders.first;

  /// The refusal of a charge, naming [detail].
  Matcher refuses(String detail) =>
      throwsA(isA<OrderRefusal>().having((r) => r.missing, 'missing', [detail]));

  test('goods to deliver get the freight, one charge however often the order is saved', () async {
    await open();
    final first = await save([_mugs()]);
    expect(first.lines.map((l) => l.charge?.code), [null, 'FREIGHT']);
    expect((first.lines.last.unitPrice, first.lines.last.charge?.auto), ('15', true));
    final again = await save(first.lines, had: await last());
    expect(again.lines.map((l) => l.lineId), first.lines.map((l) => l.lineId));
    expect(again.lines.last.charge, first.lines.last.charge);
  });

  test('goods that are fetched, and those worth the free amount, get none', () async {
    await open();
    final fetched = await save([_mugs()], more: {DocumentHandover.modeKey: DeliveryMode.pickup.wire});
    expect(fetched.lines, hasLength(1));
    expect((await save([_mugs(quantity: '49')])).lines, hasLength(2));
    expect((await save([_mugs(quantity: '50')])).lines, hasLength(1));
  });

  test('a removed charge stays away until it is asked for again', () async {
    await open();
    final first = await save([_mugs()]);
    final without = await save([first.lines.first], had: await last(), more: {'charges_declined': ['freight']});
    expect(without.lines, hasLength(1));
    final back = await save(without.lines, had: await last(), more: {'charges_declined': <String>[]});
    expect(back.lines.last.charge?.code, 'FREIGHT');
  });

  test('the word of the line, the order, the customer and the business stops the charges, the nearest one decides', () async {
    await open();
    const stop = SalesPolicies({'delivery_charges': false});
    final policies = container.read(billingCustomerRepositoryProvider).policies;
    expect((await save([_mugs().withPolicies(stop)])).lines, hasLength(1));
    await expectLater(save([_mugs().withPolicies(stop), _packing]), refuses('line_2_charge:line'));
    expect((await save([_mugs()], more: {'policies': stop.toWire()})).lines, hasLength(1));
    await expectLater(save([_mugs(), _packing], more: {'policies': stop.toWire()}), refuses('line_2_charge:order'));
    await policies.setPolicy(_space, SalesPolicy.deliveryCharges, SalesPolicyScope.customer, _lumi, allowed: false);
    await expectLater(save([_mugs(), _packing]), refuses('line_2_charge:customer'));
    final allowed = await save([_mugs(), _packing], more: {'policies': {'delivery_charges': true}});
    expect(allowed.lines.map((l) => l.charge?.code), [null, 'PACKING', 'FREIGHT']);
    await policies.setPolicy(_space, SalesPolicy.deliveryCharges, SalesPolicyScope.customer, _lumi, allowed: null);
    (policies as FakeSalesPolicyRepository).businessCharges = () => false;
    await expectLater(save([_mugs(), _packing]), refuses('line_2_charge:workspace'));
  });

  test('while the function is off a typed charge is refused and one that came by itself goes', () async {
    await open([
      enabledFeaturesSyncProvider.overrideWithValue({
        for (final f in featureManifest.keys) if (f != WorkspaceFeature.deliveryCharges) f,
      }),
    ]);
    await expectLater(save([_mugs(), _packing]), refuses('line_2_charge:feature'));
    const came = StandaloneLine(
      description: 'Freight',
      quantity: '1',
      unitCode: 'flat',
      unitLabel: 'flat',
      unEceCode: 'LS',
      unitPrice: '15',
      charge: DocumentCharge(code: 'FREIGHT', auto: true, group: 'auto'),
    );
    expect((await save([_mugs(), came])).lines.map((l) => l.charge), [null]);
  });

  test('a quote gets the same charge, and a refused new one leaves no quote behind', () async {
    await open();
    final quotes = container.read(customerQuoteRepositoryProvider);
    final before = (await quotes.quotes(_space)).length;
    QuoteDraftInput draft(List<StandaloneLine> lines) => QuoteDraftInput(
      subjectId: _lumi,
      lines: lines,
      header: QuoteHeader(handover: DocumentHandover({DocumentHandover.modeKey: DeliveryMode.delivered.wire})),
    );
    final saved = await quotes.saveDraft(_space, input: draft([_mugs()]));
    final quote = await quotes.quote(_space, saved.quoteId);
    expect(quote.draft!.lines.map((l) => l.charge?.code), [null, 'FREIGHT']);
    await container
        .read(billingCustomerRepositoryProvider)
        .policies
        .setPolicy(_space, SalesPolicy.deliveryCharges, SalesPolicyScope.customer, _lumi, allowed: false);
    await expectLater(
      quotes.saveDraft(_space, input: draft([_mugs(), _packing])),
      throwsA(isA<QuoteRefusal>().having((r) => r.missing, 'missing', ['line_2_charge:customer'])),
    );
    expect((await quotes.quotes(_space)).length, before + 1);
  });

  test('confirmed, printed and invoiced the charge is the line it is, and nothing is left to deliver of it', () async {
    await open();
    // an order is confirmed only with goods the stock knows
    final draft = await save([_mugs(itemId: 'demo-item-mugs')]);
    final order = await last();
    final orders = container.read(customerOrderRepositoryProvider);
    await orders.confirm(_space, order.id, revision: draft.revision, version: draft.draftVersion);
    final confirmed = await orders.orderById(_space, order.id);
    // 20.00 of mugs and 15.00 of freight, at 20 %
    expect(confirmed.current!.lines.map((l) => l.description), ['Mug', 'Freight']);
    expect(confirmed.current!.totals!.totalCents, 4200);
    expect([for (final line in confirmed.delivery!.lines) line.lineId], [draft.lines.first.lineId]);
    final printed = orderReportData(
      confirmed,
      confirmed.current!,
      customer: (name: 'Atelier Lumi', address: ''),
      format: (
        money: (minor) => (minor / 100).toStringAsFixed(2),
        date: isoDay,
        quantity: (text) => text,
        price: (text) => text,
        percent: (p) => '$p',
        unitQuantity: (_, _) => null,
        minorPerMajor: 100,
      ),
      head: (kind: 'Order confirmation', issuedBy: 'Atelier du Marché'),
    );
    expect('${(printed['lines']! as List).last}', allOf(contains('Freight'), contains('15.00')));
    expect((printed['net_total'], printed['total']), ('35.00', '42.00'));
    final day = confirmed.current!.orderedOn;
    final prepared = await orders.prepareInvoice(_space, order.id, serviceDate: day, dueOn: day);
    expect(prepared.missing, isEmpty);
    final issued = await orders.invoice(_space, order.id, draftRevision: prepared.draftRevision, requestId: 'charged');
    final invoice = (await container.read(invoiceQueriesProvider).fetchInvoices(_space)).singleWhere((i) => i.id == issued.invoiceId);
    expect(invoice.lines.map((l) => l.label), ['Mug', 'Freight']);
    expect(invoice.totalCents, 4200);
  });

  test('one order of the Demo shows its freight', () async {
    await open();
    final orders = (await container.read(customerOrderRepositoryProvider).orders(_space)).orders;
    final charged = orders.where((o) => o.draft?.lines.any((l) => l.charge?.code == 'FREIGHT') ?? false);
    expect(charged, hasLength(1));
  });

  test('the save writes the choice of the code into a typed charge, whatever was sent', () async {
    await open(_ownRate(ChargeGoesWith.service));
    final saved = await save([_mugs(), _packing]);
    expect(saved.lines.last.charge?.goesWith, ChargeGoesWith.service);
    await open(_ownRate(ChargeGoesWith.goods));
    expect((await save([_mugs(), _packing])).lines.last.charge?.goesWith, ChargeGoesWith.goods);
  });
}
