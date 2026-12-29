// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo keeps goods of cancelled invoices as the server does: what stays with the customer moves nothing and is listed,
// what is back is on the shelf again, invoicing again takes nothing twice, and a corrected return leads to the same list.
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_reversals.dart';
import 'package:deskilo/core/demo/data/money/demo_goods_delivery.dart' show DemoGoodsDelivery;
import 'package:deskilo/core/demo/data/money/demo_standalone_invoice_commands.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_customer_quote_seed.dart' show demoDeliveredInvoiceId;
import 'package:deskilo/features/money/domain/goods_with_customer.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart' show goodsDeliveryPortProvider;
import 'package:deskilo/features/money/providers/goods_with_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/real_async.dart';

void main() {
  late ProviderContainer container;
  late DemoStandaloneInvoiceCommands commands;
  late DemoStockLedger ledger;
  var requests = 0;

  /// The metres of cable in the main store.
  String shelf() => ledger.balance('demo-item-cable', 'demo-place-main').text;

  setUp(() async {
    container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(demoFirstSpaceId);
    // what the seed delivers is done before anyone looks at the invoices
    await (container.read(goodsDeliveryPortProvider) as DemoGoodsDelivery).seeded;
    commands = container.read(standaloneInvoiceCommandsProvider) as DemoStandaloneInvoiceCommands;
    ledger = commands.goods! as DemoStockLedger;
    await untilReal(
      () async => (await container.read(invoiceQueriesProvider).fetchInvoices(demoFirstSpaceId)).any((i) => i.creditOfInvoiceId != null),
      what: 'the seeded invoices',
    );
    // the seed's credit note brings its metres back a moment after it is written
    await untilReal(() async => shelf() == '1969', what: 'the seeded goods');
  });

  GoodsWithCustomerPort port() => container.read(goodsWithCustomerPortProvider);

  /// Issues the draft [id] in its [revision].
  Future<String> issue(String id, int revision) async =>
      (await commands.issue(workspaceId: demoFirstSpaceId, draftId: id, revision: revision, requestId: 'req-${requests++}')).invoiceId;

  /// An invoice of three metres of cable for member-2, which leave the main store with it.
  Future<String> sell() async {
    commands.goodsOnDelivery = () => false;
    final sample = commands.drafts.values.expand((d) => d.draft.lines).firstWhere((l) => l.itemId == 'demo-item-cable');
    final saved = await commands.saveDraft(
      workspaceId: demoFirstSpaceId,
      draft: StandaloneDraft(
        subjectMemberId: 'member-2',
        serviceDate: DateTime(2026, 11, 2),
        dueOn: DateTime(2026, 11, 15),
        lines: [
          sample.copyWith(quantity: '3').withLineId('line-cable'),
        ],
      ),
    );
    return issue(saved.draftId, saved.revision);
  }

  /// Cancels [invoice] with [goods] as the answers.
  Future<void> cancel(String invoice, GoodsAnswers? goods) => container
      .read(invoiceActionCommandsProvider)
      .voidInvoice(invoice, requestId: 'void-${requests++}', goods: goods);

  /// What member-2 keeps, by quantity.
  Future<List<String>> kept() async => [for (final g in (await port().ofCustomer(demoFirstSpaceId, 'member-2'))!) '${g.quantity} ${g.name}'];

  test('still with the customer: the shelf does not change, and invoicing again takes nothing twice', () async {
    final invoice = await sell();
    final before = shelf();
    final asked = (await port().ofInvoice(demoFirstSpaceId, invoice))!.single;
    expect((asked.quantity, asked.presumed), ('3', GoodsWhere.back));
    await cancel(invoice, {asked.lineId: GoodsWhere.out});
    expect(shelf(), before);
    expect(await kept(), hasLength(1));

    final draft = await port().draftAgain(demoFirstSpaceId, invoice);
    expect((await port().draftAgain(demoFirstSpaceId, invoice))['draft_id'], draft['draft_id'], reason: 'one draft, however often it is asked');
    await issue(draft['draft_id']! as String, draft['revision']! as int);
    expect(shelf(), before);
    expect(await kept(), isEmpty);
    await expectLater(port().draftAgain(demoFirstSpaceId, invoice), throwsA(isA<PostgrestException>()));
  });

  test('back, or without an answer: the goods are on the shelf again and nothing is listed', () async {
    for (final answer in [
      {'line-cable': GoodsWhere.back},
      null,
    ]) {
      final before = shelf();
      final invoice = await sell();
      expect(shelf(), isNot(before));
      await cancel(invoice, answer);
      expect(shelf(), before);
      expect(await kept(), isEmpty);
    }
  });

  test('the seeded invoice whose mugs were delivered apart asks, with nothing chosen, and its mugs can stay', () async {
    final money = commands.money;
    await untilReal(() async => demoDeliveredInvoiceId(money, demoFirstSpaceId) != null, what: 'the delivered goods');
    final invoice = demoDeliveredInvoiceId(money, demoFirstSpaceId)!;
    await untilReal(() async => (await port().ofInvoice(demoFirstSpaceId, invoice))!.isNotEmpty, what: 'the seeded delivery');
    final asked = (await port().ofInvoice(demoFirstSpaceId, invoice))!.single;
    expect((asked.quantity, asked.presumed), ('12', null));
    await cancel(invoice, {asked.lineId: GoodsWhere.out});
    final customer = money.invoices.firstWhere((i) => i.id == invoice).memberId;
    expect((await port().ofCustomer(demoFirstSpaceId, customer))!.single.quantity, '12');
  });

  test('an answer that leaves a line out is refused, and the invoice stands', () async {
    final invoice = await sell();
    await expectLater(cancel(invoice, const {}), throwsA(isA<PostgrestException>().having((e) => '${e.details}', 'details', contains('goods_unanswered'))));
    final read = (await container.read(invoiceQueriesProvider).fetchInvoices(demoFirstSpaceId)).firstWhere((i) => i.id == invoice);
    expect(read.isVoided, isFalse);
  });

  test('a corrected return puts the goods in the list, and they are received back once more', () async {
    final before = shelf();
    final invoice = await sell();
    await cancel(invoice, const {'line-cable': GoodsWhere.back});
    final returns = container.read(stockReversalsProvider) as DemoStockReversals;
    final back = ledger.movements.firstWhere((m) => m.reason == 'return_in' && m.causes['invoice'] == invoice);
    await returns.makeReturn(demoFirstSpaceId, 'fix', StockReturnKind.correction, [
      (lineId: 'fix-1', sourceMovementId: back.id, quantity: '3', locationId: null, note: '', again: null),
    ], 'fix');
    final again = (await port().ofCustomer(demoFirstSpaceId, 'member-2'))!.single;
    expect(again.quantity, '3');
    await returns.makeReturn(demoFirstSpaceId, 'back', StockReturnKind.customer, [
      (lineId: 'back-1', sourceMovementId: again.movements.single, quantity: '3', locationId: 'demo-place-main', note: '', again: null),
    ], 'back');
    expect(shelf(), before);
    expect(await kept(), isEmpty);
  });
}
