// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 -- the Demo's reference business holds a credited goods invoice: 10 m of installation cable invoiced to Bruno
// Kessler, a credit note of 4 m that cites the invoice, and the 4 m back in the main store as the credit note's
// customer return. The store's cable reads 1975 - 10 + 4 = 1969 m, and a second seed writes nothing twice.
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/money/demo_standalone_invoice_commands.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_customer_quote_seed.dart';
import 'package:deskilo/features/money/domain/credit_note_check.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/real_async.dart';

void main() {
  test('the reference business holds a cable invoice, its credit note, and the credited metres back in the store', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture))
      ..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    container
        .read(activeWorkspaceIdProvider.notifier)
        .activate(demoFirstSpaceId);
    final commands = container.read(
      standaloneInvoiceCommandsProvider,
    ) as DemoStandaloneInvoiceCommands;
    final ledger = commands.goods! as DemoStockLedger;

    Future<List<Invoice>> invoices() =>
        container.read(invoiceQueriesProvider).fetchInvoices(demoFirstSpaceId);
    await untilReal(
      () async => (await invoices()).any((i) => i.creditOfInvoiceId != null),
      what: 'the credited goods invoice',
    );
    final all = await invoices();
    final credit = all.firstWhere((i) => i.creditOfInvoiceId != null);
    final sold = all.firstWhere((i) => i.id == credit.creditOfInvoiceId);
    expect(sold.memberId, 'member-2');
    expect(sold.totalCents, greaterThan(0));
    expect(credit.totalCents, lessThan(0));
    expect(
      credit.totalCents.abs() * 10,
      sold.totalCents * 4,
      reason: '4 of the 10 m, at the invoiced price',
    );

    expect(
      ledger.balance('demo-item-cable', 'demo-place-main').text,
      '1969',
      reason: '1975 - 10 + 4',
    );
    final back = ledger.movements
        .where(
          (m) =>
              m.itemId == 'demo-item-cable' && m.causes['invoice'] == credit.id,
        )
        .toList();
    expect(back, hasLength(1));
    expect(back.single.quantity.text, '4');

    // the same session seeding again replays both requests: nothing is issued or moved twice
    await seedDemoCreditedGoods(
      fixture.space(DemoSpaceKey.home).money,
      ledger,
      demoFirstSpaceId,
      fixture.seededAt,
    );
    expect((await invoices()).length, all.length);
    expect(ledger.balance('demo-item-cable', 'demo-place-main').text, '1969');

    // the check of a further credit note keeps nothing, and the issue makes what it named
    final line = creditableLines(sold, all).single;
    final lines = [(lineId: line.lineId, quantity: '1')];
    Future<CreditNotePreview> check(CreditNoteGoods? goods) => commands.previewCreditNote(
      workspaceId: demoFirstSpaceId,
      invoiceId: sold.id,
      lines: lines,
      goods: goods,
    );
    final checked = await check(null);
    expect((await invoices()).length, all.length, reason: 'a check issues nothing');
    expect(checked.totalCents * 10, sold.totalCents);
    expect(checked.netCents + checked.vatCents, checked.totalCents);
    expect(checked.hasGoods, isTrue);
    expect(checked.goodsPlaces.single.id, 'demo-place-main');
    await expectLater(
      check(const CreditNoteGoods(CreditGoodsTo.place, placeId: 'demo-place-customer')),
      throwsA(isA<PostgrestException>().having((e) => e.details, 'details', 'goods_place')),
    );

    Future<Invoice> issue(String id, CreditNoteGoods goods, String reason) async {
      final issued = await commands.issueCreditNote(
        workspaceId: demoFirstSpaceId,
        invoiceId: sold.id,
        requestId: id,
        lines: lines,
        reason: reason,
        goods: goods,
      );
      return (await invoices()).firstWhere((i) => i.id == issued.invoiceId);
    }

    final shelfBefore = ledger.balance('demo-item-cable', 'demo-place-shelf');
    final stays = await issue('stays', const CreditNoteGoods(CreditGoodsTo.customer), 'damaged');
    expect(-stays.totalCents, checked.totalCents);
    expect(stays.correctionReason, 'damaged');
    expect(ledger.balance('demo-item-cable', 'demo-place-main').text, '1969', reason: 'the customer keeps it');
    await issue('shelf', const CreditNoteGoods(CreditGoodsTo.place, placeId: 'demo-place-shelf'), ' Agreed by phone ');
    expect(ledger.balance('demo-item-cable', 'demo-place-main').text, '1969');
    expect((ledger.balance('demo-item-cable', 'demo-place-shelf') - shelfBefore).text, '1');
  });
}
