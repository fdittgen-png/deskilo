// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sale by card before and after the terminal: a sale the server refuses never reaches the terminal and leaves the
// basket as it is; a card that paid is said as paid, the sale is kept, tried again under the same request id, and the
// next customer never waits for it.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The Demo's till, whose card request and sale fail with the next of the errors given.
class _Till extends DemoTill {
  _Till() : super(country: 'FR', currency: 'EUR', vatPercent: 20);

  final cardErrors = <Exception>[], saleErrors = <Exception>[];

  /// The request ids the sale was sent under.
  final sent = <String>[];

  /// The receipts whose sale was let go before its payment.
  final letGo = <String>[];

  @override
  Future<TillCardAsked> requestCard(String workspaceId, {required String requestId, required String receiptId, required int amountMinor}) {
    if (cardErrors.isNotEmpty) throw cardErrors.removeAt(0);
    return super.requestCard(workspaceId, requestId: requestId, receiptId: receiptId, amountMinor: amountMinor);
  }

  @override
  Future<TillSold> finalize(String workspaceId, {required String requestId, required String receiptId, required int expectedRevision, required List<TillTender> tenders}) async {
    sent.add(requestId);
    final error = saleErrors.isEmpty ? null : saleErrors.removeAt(0);
    // a lost answer: the server made the sale and nobody heard it
    if (error is! PostgrestException) {
      final sold = await super.finalize(workspaceId, requestId: requestId, receiptId: receiptId, expectedRevision: expectedRevision, tenders: tenders);
      if (error == null) return sold;
    }
    throw error!;
  }
}

/// A till with one article in its basket.
Future<(TillSession, _Till)> _ringUp() async {
  final till = _Till();
  var n = 0;
  final s = TillSession(port: till, workspaceId: 'ws', requestIds: () => 'req-${++n}');
  await s.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'piece');
  return (s, till);
}

const _closed = PostgrestException(message: 'open the till first', code: DkCode.dkl12, details: '{"reason": "till_open_first"}');

void main() {
  test('a sale refused before the card: no card is asked, the basket stays and is paid another way', () async {
    final (s, till) = await _ringUp();
    till.cardErrors.add(const PostgrestException(message: 'not enough', code: DkCode.dkg03));
    await s.payCard();
    expect(s.state.value.card, isNull);
    expect(s.state.value.problem, isA<PostgrestException>());
    expect(s.state.value.lines, hasLength(1));
    expect(s.state.value.draft, isNotNull);
    await s.payCash(s.state.value.draft!.totals.grossMinor);
    expect(s.state.value.sold, isNotNull);
  });

  test('the card paid and the sale is refused: said as paid, tried again, one receipt', () async {
    final (s, till) = await _ringUp();
    await s.payCard();
    till.saleErrors.add(_closed);
    await s.cardAnswer('accepted');
    expect(s.state.value.cardPaid, isTrue);
    expect(s.state.value.cardUnknown, isFalse);
    expect(s.state.value.problem, isA<PostgrestException>());
    await s.confirmSale();
    expect(s.state.value.sold, isNotNull);
    expect(s.state.value.cardPaid, isFalse);
    expect(till.sent.toSet(), hasLength(1), reason: 'the same sale goes under the request id it had');
    expect((await till.book('ws')).issued, hasLength(1));
  });

  test('the card paid and no answer comes: the retry hears of the sale already made', () async {
    final (s, till) = await _ringUp();
    await s.payCard();
    till.saleErrors.add(Exception('connection lost'));
    await s.cardAnswer('accepted');
    expect(s.state.value.cardPaid, isTrue);
    expect(s.state.value.sold, isNull);
    await s.confirmSale();
    expect(s.state.value.sold, isNotNull);
    expect(till.sent.toSet(), hasLength(1));
    expect((await till.book('ws')).issued, hasLength(1));
  });

  test('the next customer is served while a paid sale waits in the receipts, answered or not', () async {
    for (final error in [_closed, Exception('connection lost')]) {
      final (s, till) = await _ringUp();
      await s.payCard();
      till.saleErrors.add(error);
      await s.cardAnswer('accepted');
      s.next();
      expect(s.state.value.lines, isEmpty);
      expect(s.state.value.card, isNull);
      expect((await till.book('ws')).receipts, hasLength(1), reason: 'the paid sale is kept');
    }
  });
}
