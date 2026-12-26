// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery charges of the Demo's quotes and orders, through its own composition: the freight that comes by itself
// when a draft is saved, when it goes again, and the refusals the server has for a charge a person typed.
import 'package:deskilo/core/demo/data/fake_sales_policies.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/document_charge.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/replacing_overrides.dart';

const _lumi = 'demo-customer-lumi';
const _space = demoFirstSpaceId;

/// Goods to deliver, [quantity] at 10.00 each.
StandaloneLine _mugs({String quantity = '2'}) => StandaloneLine(
  description: 'Mug',
  quantity: quantity,
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  supply: 'goods',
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

void main() {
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

  test('one order of the Demo shows its freight', () async {
    await open();
    final orders = (await container.read(customerOrderRepositoryProvider).orders(_space)).orders;
    final charged = orders.where((o) => o.draft?.lines.any((l) => l.charge?.code == 'FREIGHT') ?? false);
    expect(charged, hasLength(1));
  });
}
