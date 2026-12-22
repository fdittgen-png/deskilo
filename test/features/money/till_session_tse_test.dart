// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4931 -- a sale let go before its tender is told to the server, so its German TSE transaction ends cancelled then,
// not at the close of the session: the basket emptied line by line, or dropped for the next customer. A sale paid is
// never let go, and a port that keeps no TSE transaction is asked nothing.
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_sale_cancel.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/until_true.dart';

/// A server pricing every line at 1.00 and selling for cash; the sales let go are kept.
class _Port implements TillPort, TillSaleCancelPort {
  final emptiedSales = <String>[];
  int _revision = 0;
  int _receipt = 0;

  @override
  Future<void> emptied(String workspaceId, String receiptId) async => emptiedSales.add(receiptId);

  @override
  Future<TillDraft> draft(String workspaceId, {required String requestId, required List<TillLine> lines, String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()}) async =>
      TillDraft(
        receiptId: receiptId ?? 'r-${++_receipt}',
        revision: ++_revision,
        totals: TillTotals(netMinor: 100 * lines.length, taxMinor: 0, grossMinor: 100 * lines.length, currency: 'EUR'),
        lines: [for (final l in lines) TillPricedLine(label: l.name, grossMinor: 100, quantity: l.quantity)],
        issueReceipt: 'supported',
      );

  @override
  Future<TillSold> finalize(String workspaceId, {required String requestId, required String receiptId, required int expectedRevision, required List<TillTender> tenders}) async =>
      TillSold(receiptId: receiptId, number: 'R-1', totals: TillTotals(netMinor: 0, taxMinor: 0, grossMinor: tenders.single.amountMinor, currency: 'EUR'));

  @override
  Future<TillCardAsked> requestCard(String workspaceId, {required String requestId, required String receiptId, required int amountMinor}) =>
      throw UnimplementedError('this fake takes no card');

  @override
  Future<({String state, String? reconciliation})> resolveCard(String workspaceId, {required String requestId, required String tenderId, required String outcome, String providerRef = ''}) =>
      throw UnimplementedError('this fake takes no card');

  @override
  Future<TillReadiness> readiness(String workspaceId) => throw UnimplementedError();

  @override
  Future<CounterReceiptDocument> receipt(String workspaceId, String receiptId) => throw UnimplementedError();
}

TillSession _session(TillPort port) {
  var n = 0;
  return TillSession(port: port, workspaceId: 'ws', requestIds: () => 'req-${++n}');
}

void main() {
  test('the basket emptied line by line lets the sale go: the server is told once', () async {
    final port = _Port();
    final s = _session(port);
    await s.add(itemId: 'bread', name: 'Bread', unit: 'piece');
    await s.remove(0);
    await untilTrue(() => port.emptiedSales.isNotEmpty, reason: 'the sale was never let go');
    expect(port.emptiedSales, ['r-1']);
    await s.add(itemId: 'bread', name: 'Bread', unit: 'piece');
    expect(s.state.value.draft?.receiptId, 'r-2', reason: 'the next line starts a sale of its own');
  });

  test('the next customer drops a basket nobody paid: the sale is let go', () async {
    final port = _Port();
    final s = _session(port);
    await s.add(itemId: 'bread', name: 'Bread', unit: 'piece');
    s.next();
    await untilTrue(() => port.emptiedSales.isNotEmpty, reason: 'the sale was never let go');
    expect(port.emptiedSales, ['r-1']);
  });

  test('a sale paid is never let go', () async {
    final port = _Port();
    final s = _session(port);
    await s.add(itemId: 'bread', name: 'Bread', unit: 'piece');
    await s.payCash(100);
    expect(s.state.value.sold, isNotNull);
    s.next();
    await pumpEventQueue();
    expect(port.emptiedSales, isEmpty);
  });
}
