// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's café, from the sale to the bank: a coffee and a mug on one receipt without a count of the coffee, paid partly
// with a meal voucher and partly in cash. The closing has a line for each, the money of a return goes back the way it came,
// and what the voucher company owes stands open at the bank, in the books and apart from the card sales.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_pick.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_core_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_outbox_journeys.dart' show withDemoSession;

const _ws = 'ws-1';
const _front = 'demo-till-front';
const _lines = [
  TillLine(itemId: 'service-coffee', name: 'Coffee', quantity: '2', unit: 'unit'),
  TillLine(itemId: 'demo-item-mugs', name: 'Mugs', quantity: '1', unit: 'piece'),
];

/// The code and the reason of the refusal [act] is answered with.
Future<(String?, Object?)> _refusal(Future<Object?> Function() act) async {
  try {
    await act();
  } on PostgrestException catch (e) {
    final said = '${e.details}';
    return (e.code, said.startsWith('{') ? (jsonDecode(said) as Map)['reason'] : said);
  }
  fail('nothing was refused');
}

/// Sells [_lines] at [till], [vouchers] of it by voucher and the rest in cash; the receipt and what it comes to.
Future<({String id, int total})> _sell(DemoTill till, int vouchers) async {
  final d = await till.draft(_ws, requestId: 'draft', lines: _lines, header: const TillDraftHeader(tillId: _front));
  final total = d.totals.grossMinor;
  await till.finalize(_ws, requestId: 'pay', receiptId: d.receiptId, expectedRevision: d.revision, tenders: [
    TillTender(kind: TenderKind.mealVoucher.wire, amountMinor: vouchers),
    TillTender(kind: TenderKind.cash.wire, amountMinor: total - vouchers),
  ]);
  return (id: d.receiptId, total: total);
}

/// Runs [body] at the till of the Demo's own business, in an app that is open and has read its settings.
Future<void> _atTheTill(Future<void> Function(DemoFixture fixture, DemoTill till, String today) body) => withDemoSession((fixture, outbox, c) async {
  c
    ..listen(currentWorkspaceProvider, (_, _) {})
    ..listen(myPermissionsProvider, (_, _) {})
    ..listen(currentSettingsProvider, (_, _) {});
  await c.read(currentWorkspaceProvider.future);
  await c.read(currentSettingsProvider.future);
  await body(fixture, c.read(tillPortProvider) as DemoTill, '${fixture.seededAt}'.substring(0, 10));
});

void main() {
  test('sold, half brought back and closed: every list names the vouchers apart, and the books balance', () => _atTheTill((fixture, till, today) async {
    final drawer = till.drawer!;
    final opened = await drawer.openSession(_ws, requestId: 'open', tillId: _front, floatMinor: 10000);
    final sale = await _sell(till, 500);
    final coffee = (await till.book(_ws)).byId(sale.id)!.lines.first;
    expect((coffee.label, coffee.goods, coffee.grossMinor), ('Coffee', false, 240), reason: 'at its promotion, without a count');

    // everything is brought back: the voucher's part as a voucher, the rest as money, neither beyond its own
    await till.correct(_ws, requestId: 'back', originalId: sale.id, reason: 'Not as ordered', lines: [
      for (final l in (await till.book(_ws)).byId(sale.id)!.lines) CounterBookQuantity(lineId: l.id, quantity: l.quantity),
    ]);
    final book = await till.book(_ws);
    final correction = book.receipts.singleWhere((r) => r.correctsId == sale.id);
    expect(book.voucherSplitOf(correction), (voucher: 500, otherwise: sale.total - 500));
    Future<void> refund(String id, String kind, int minor) => till.refund(
      _ws, requestId: id, correctionId: correction.id, parts: [CounterRefundPart(kind: kind, amountMinor: minor)],
    );
    expect(await _refusal(() => refund('r1', 'meal_voucher', 501)), (DkCode.dkl08, 'refund_voucher'));
    expect(await _refusal(() => refund('r2', 'cash', sale.total)), (DkCode.dkl08, 'refund_voucher_first'));
    await refund('r3', 'meal_voucher', 200);
    expect((await till.book(_ws)).voucherSplitOf((await till.book(_ws)).byId(correction.id)!), (voucher: 300, otherwise: sale.total - 500));

    final expected = (await drawer.expected(_ws, sessionId: opened.sessionId)).expectedMinor ?? 10000 + sale.total - 500;
    await drawer.closeSession(_ws, requestId: 'close', sessionId: opened.sessionId, count: DrawerCount(countedMinor: expected, bankedMinor: 0));
    final day = await drawer.closeDay(_ws, requestId: 'day', businessDate: today);
    expect(day.salesByTender, {'cash': sale.total - 500, 'meal_voucher': 500});
    expect(day.salesTotalMinor, sale.total);
    expect(day.refunds, {'meal_voucher': 200});

    final open = fixture.space(DemoSpaceKey.home).money.till()!.cardsOpen(const []);
    expect([for (final d in open) if (d.kind == 'meal_voucher') d.cents], [300], reason: 'what the voucher company owes');
    final books = fixture.stores.at(DemoSpaceKey.home).books;
    final on = DateTime.parse(today);
    final journal = await books.fetchPostings(_ws, books.profiles.first.issuerSiteId, on, on);
    expect(journal.postings.every((p) => p.balanced), isTrue);
    expect(
      journal.postings.expand((p) => p.lines).where((l) => l.role == BookRole.cardReceipts && l.qualifier == 'meal_voucher')
          .fold<int>(0, (sum, l) => sum + l.debit.minor - l.credit.minor),
      300,
    );
  }));

  test('a business that takes no vouchers refuses one and keeps the sale open', () => _atTheTill((fixture, till, today) async {
    await till.drawer!.openSession(_ws, requestId: 'open', tillId: _front, floatMinor: 10000);
    till.mealVouchers = () => false;
    expect(await _refusal(() => _sell(till, 500)), (DkCode.dkl06, 'meal_vouchers_off'));
    till.mealVouchers = () => true;
    expect((await _sell(till, 500)).total, greaterThan(500));
  }));
}
