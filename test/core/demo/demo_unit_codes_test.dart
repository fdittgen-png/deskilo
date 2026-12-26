// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo asks for a code of the customer on each mug of Atelier Lumi, because Lumi's own code for the mugs does; it checks
// them as the server does and in its order, and keeps them on the delivery and nowhere else.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/customer_item_code.dart';
import 'package:deskilo/features/money/domain/report_data.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/features/money/providers/customer_item_code_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_journey.dart';

/// A line of [quantity] of [item], in pieces or in [metres].
StandaloneLine _line(String item, String quantity, {bool metres = false}) => StandaloneLine(
  description: item, quantity: quantity, unitCode: metres ? 'm' : 'piece', unitLabel: metres ? 'm' : 'pc',
  unEceCode: metres ? 'MTR' : 'C62', unitPrice: '9',
  supply: 'goods', itemId: item,
);

/// A refusal at [line] and [place] for [reason], with [more] of its facts.
Matcher _refused(String line, int place, String reason, [String more = '']) => throwsA(
  isA<PostgrestException>()
      .having((e) => e.code, 'code', DkCode.dkj10)
      .having((e) => e.details, 'details', allOf(contains('"line_id":"$line"'), contains('"pick":$place,'), contains('"$reason"'), contains(more))),
);

void main() {
  testWidgets('three mugs bear three codes, checked as the server checks them, and kept in their order', (tester) async {
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/stock'}));
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final orders = container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
    final port = container.read(goodsDeliveryPortProvider);
    String order(String customer) {
      orders.seedConfirmed(demoFirstSpaceId,
          subjectId: customer, lines: [_line('demo-item-mugs', '3'), _line('demo-item-cable', '1', metres: true)], orderedOn: journey.fixture.seededAt);
      return orders.owing(demoFirstSpaceId).last.id;
    }

    final id = order('demo-customer-lumi');
    final lines = orders.linesInForce(demoFirstSpaceId, id);
    final (mugs, cable) = (lines.first.lineId!, lines.last.lineId!);
    var request = 0;
    Future<void> deliver(Map<String, String> what, Map<String, List<String>> codes) => port.deliver(
      demoFirstSpaceId, GoodsDeliverySource.order, id,
      lines: {for (final e in what.entries) e.key: ExactQuantity.parse(e.value)},
      requestId: 'r${request++}',
      extras: DeliveryExtras(unitCodes: codes),
    );
    final facts = await port.facts(demoFirstSpaceId, GoodsDeliverySource.order, id);
    expect(facts.unitCodes.keys, [mugs]);
    expect(facts.deliveredUnitCodes, isEmpty);

    await expectLater(deliver({cable: '1'}, {cable: ['A']}), _refused(cable, 1, 'unit_codes_not_asked'));
    await expectLater(deliver({mugs: '0.5'}, const {}), _refused(mugs, 1, 'unit_codes_not_whole', '"needed":"0.5"'));
    await expectLater(deliver({mugs: '3'}, {mugs: ['A', 'B']}), _refused(mugs, 1, 'unit_codes_count', '"named":"2","needed":"3"'));
    await expectLater(deliver({mugs: '2'}, {mugs: ['A', ' ']}), _refused(mugs, 2, 'unit_code_empty'));
    await expectLater(deliver({mugs: '2'}, {mugs: ['A', 'x' * 97]}), _refused(mugs, 2, 'unit_code_too_long'));
    await expectLater(deliver({mugs: '2'}, {mugs: ['A', 'A']}), _refused(mugs, 2, 'unit_code_twice', '"code":"A"'));
    expect(await port.deliveries(demoFirstSpaceId, GoodsDeliverySource.order, id), isEmpty, reason: 'nothing moved');

    await deliver({mugs: '2'}, {mugs: ['THEIRS-2', 'THEIRS-1']});
    final after = await port.facts(demoFirstSpaceId, GoodsDeliverySource.order, id);
    final made = await port.deliveries(demoFirstSpaceId, GoodsDeliverySource.order, id);
    expect(after.codesOn(made.single.id, mugs), ['THEIRS-2', 'THEIRS-1']);

    // the invoice of the order bears none of them
    await deliver({mugs: '1', cable: '1'}, {mugs: ['THEIRS-3']});
    final money = journey.fixture.space(DemoSpaceKey.home).money;
    final prepared = await orders.prepareInvoice(demoFirstSpaceId, id, serviceDate: money.clock(), dueOn: money.clock());
    final issued = await orders.invoice(demoFirstSpaceId, id, draftRevision: prepared.draftRevision, requestId: 'invoice');
    final invoice = money.invoices.singleWhere((i) => i.id == issued.invoiceId);
    final paper = invoiceReportData(
      reportStringsOf(AppLocalizationsEn(), formatLocale: 'en'), invoice, reference: ActiveTaxReference.current, proforma: false, copy: false,
    ).toString();
    expect(paper, contains('demo-item-mugs'), reason: 'the line is there by its description');
    expect(paper, isNot(contains('THEIRS-')));

    // the order asks because the customer's code does: switched off there, the next order asks for none
    final codes = container.read(customerItemCodesPortProvider);
    final asking = (await codes.codes(demoFirstSpaceId, customerId: 'demo-customer-lumi')).singleWhere((c) => c.perUnit);
    expect(asking.article.id, 'demo-item-mugs');
    final next = order('demo-customer-lumi');
    Future<Iterable<String>> asked() async => (await port.facts(demoFirstSpaceId, GoodsDeliverySource.order, next)).unitCodes.keys;
    expect(await asked(), hasLength(1));
    await codes.save(
      demoFirstSpaceId, const CustomerItemCodeDraft(perUnit: false),
      codeId: asking.id, expectedRevision: asking.revision, requestId: 'no code on each unit',
    );
    expect(await asked(), isEmpty);

    final other = order('demo-customer-weiss');
    final free = await port.facts(demoFirstSpaceId, GoodsDeliverySource.order, other);
    expect(free.unitCodes, isEmpty, reason: 'another customer asks for none');
  });
}
