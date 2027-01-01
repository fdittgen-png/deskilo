// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5003 -- the Demo's recovery cases: each opens its own permitted Demo destination, a second delivery accepts only
// what is still open and a retry of it changes nothing, and an accepted instalment lowers the reminder while the
// settlement keeps its evidence. The invariant: a recovery case is reachable, repeatable and leaves its records true.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_recovery.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every recovery case opens a distinct permitted demo destination', () {
    final cases = demoRecoveryCases(AppLocalizationsEn());
    expect({for (final c in cases) (c.link.workspaceId, c.link.to, c.link.record)}, hasLength(cases.length));
    for (final c in cases) {
      expect(demoLinkRoutes, contains(c.link.to));
    }
  });

  test('an example calls the goods what the Demo calls them, in the language of the page', () {
    for (final (language, beans, mugs) in const [('en', 'Coffee beans', 'Mugs'), ('de', 'Kaffeebohnen', 'Tassen')]) {
      final said = {for (final c in demoRecoveryCases(lookupAppLocalizations(Locale(language)))) c.link.record: c.context};
      expect(said[DemoRecord.receipt], startsWith('$beans · '));
      expect(said[DemoRecord.supplierBill], startsWith('$beans · '));
      expect(said[DemoRecord.dispatch], startsWith('Chiara Rossi · $mugs · '));
    }
  });

  test('a second delivery accepts only the open quantities, and a retry is harmless', () async {
    final f = DemoFixture.build();
    final orders = f.stores.at(DemoSpaceKey.home).orders;
    final order = (await orders.fetchOrders(
      demoFirstSpaceId,
    )).singleWhere((o) => o.state == PurchaseOrderState.partlyReceived);
    final beans = order.lines.first;
    expect((beans.receivedQuantity.text, beans.rejectedQuantity.text, beans.remaining.text), ('20', '4', '16'));
    Future<PurchaseOrder> receive(String key, String units) => orders.recordReceipt(
      demoFirstSpaceId,
      key,
      PurchaseOrderReceiptDraft(
        order: order,
        receivedOn: f.seededAt,
        quantities: {1: ExactQuantity.parse(units), 2: order.lines.last.remaining},
      ),
    );
    final before = orders.receipts.length;
    await expectLater(receive('excess', '17'), throwsA(anything));
    expect(orders.receipts, hasLength(before));
    final done = await receive('finish', '16');
    expect(done.state, PurchaseOrderState.received);
    expect(done.lines.first.receivedQuantity.text, '36');
    await receive('finish', '16');
    expect(orders.receipts, hasLength(before + 1));
  });

  test('the accepted instalment reduces the reminder and settlement preserves its evidence', () async {
    final money = DemoFixture.build().money;
    final match = money.invoiceMatchesStore.values.singleWhere(
      (m) => m.invoiceId.startsWith('demo-h-inv-member-2-') && m.settles == MatchResolution.underAccepted,
    );
    final id = match.invoiceId;
    final invoice = money.invoices.singleWhere((i) => i.id == id);
    final due = invoice.totalCents - match.paidCents;
    expect(invoice.dueOn!.isBefore(money.clock()), isTrue);
    expect(due, greaterThan(0));
    expect(invoiceBalanceOf(invoice, match, all: money.invoices).remainingCents, due);
    money.dunningHolds[id] = 'Dispute';
    await expectLater(money.invoiceCommands.remindInvoice(id, requestId: 'remind-1'), throwsStateError);
    money.dunningHolds.remove(id);
    await money.invoiceCommands.remindInvoice(id, requestId: 'remind-2');
    final payment = money.ledger.singleWhere((e) => e.id == match.paymentLedgerId);
    money.ledger.add(payment.copyWith(id: 'last-transfer', amountCents: due));
    await money.invoiceCommands.matchInvoice(
      invoiceId: id,
      paymentLedgerId: 'last-transfer',
      resolution: MatchResolution.exact,
    );
    expect(money.invoiceMatchesStore[id]!.paidCents, invoice.totalCents);
    await expectLater(money.invoiceCommands.remindInvoice(id, requestId: 'remind-3'), throwsStateError);
    final history = await money.invoiceQueries.fetchReminderEvidence(id);
    expect(history.single.collectibleCents, due);
  });
}
