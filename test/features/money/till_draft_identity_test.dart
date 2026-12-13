// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4955 -- a priced basket is this basket only when every line is the line sent at its place: by the id the till sent it under
// (never by its label), at the same exact quantity, with an amount, brought back or not as sent, adding up to the total in the
// till's currency. Anything else leaves payment off and sends no finalize; a correct answer on a retry enables it once, on the
// basket as it was.
import 'package:deskilo/features/money/domain/counter_receipt_document.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/till_basket.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:flutter_test/flutter_test.dart';

const _rid = '3f2a9c1e-7b4d-4e8a-9c2f-1a2b3c4d5e6f';

TillLine _line(String item, {String quantity = '1', TillLot? lot, bool returned = false}) =>
    TillLine(itemId: item, name: item, quantity: quantity, unit: 'piece', lot: lot, returned: returned);

TillPricedLine _priced(int gross, {String quantity = '1', String? id, bool hasAmount = true, bool? returned}) =>
    TillPricedLine(label: 'any', grossMinor: gross, quantity: quantity, lineId: id, hasAmount: hasAmount, returned: returned);

TillDraft _draft(List<TillPricedLine> lines, {int? gross, String currency = 'EUR'}) => TillDraft(
  receiptId: 'r-1',
  revision: 1,
  totals: TillTotals(netMinor: 0, taxMinor: 0, grossMinor: gross ?? lines.fold(0, (a, l) => a + l.grossMinor), currency: currency),
  lines: lines,
  issueReceipt: 'supported',
);

/// A draft port that answers with what the test gives it, counting the finalizes it is asked for.
class _Port implements TillPort {
  TillDraft Function(String requestId, List<TillLine> lines)? answer;
  int finalizes = 0;

  @override
  Future<TillDraft> draft(String workspaceId, {required String requestId, required List<TillLine> lines, String? receiptId, int? expectedRevision, TillDraftHeader header = const TillDraftHeader()}) async =>
      answer!(requestId, lines);

  @override
  Future<TillSold> finalize(String workspaceId, {required String requestId, required String receiptId, required int expectedRevision, required List<TillTender> tenders}) async {
    finalizes++;
    throw StateError('no finalize in this test');
  }

  @override
  Future<TillReadiness> readiness(String workspaceId) async => const TillReadiness(country: 'FR', fiscalObligation: 'none', ready: true, operations: []);

  @override
  Future<CounterReceiptDocument> receipt(String workspaceId, String receiptId) => throw UnimplementedError();

  @override
  Future<TillCardAsked> requestCard(String workspaceId, {required String requestId, required String receiptId, required int amountMinor}) => throw UnimplementedError();

  @override
  Future<({String state, String? reconciliation})> resolveCard(String workspaceId, {required String requestId, required String tenderId, required String outcome, String providerRef = ''}) =>
      throw UnimplementedError();
}

void main() {
  final ids = tillLineIdsFor(_rid, 3)!;
  const lotA = TillLot(id: 'lot-a', code: 'A', quantity: '5');
  const lotB = TillLot(id: 'lot-b', code: 'B', quantity: '5');

  test('the ids of a call are UUIDs of its request, the same on a retry, and none for a request id that is not one', () {
    expect(ids, tillLineIdsFor(_rid, 3));
    expect(ids.toSet(), hasLength(3));
    expect(ids.every((i) => RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$').hasMatch(i)), isTrue);
    expect(tillLineIdsFor('req-1', 2), isNull);
  });

  group('what does not describe the basket', () {
    test('two products of the same quantity answered in the other order', () {
      final basket = [_line('a'), _line('b')];
      expect(tillDraftDescribes(_draft([_priced(100, id: ids[1]), _priced(200, id: ids[0])]), basket, lineIds: ids), isFalse);
    });

    test('the two lots of one item answered the wrong way round', () {
      final basket = [_line('cheese', lot: lotA), _line('cheese', lot: lotB)];
      expect(tillDraftDescribes(_draft([_priced(300, id: ids[1]), _priced(300, id: ids[0])]), basket, lineIds: ids), isFalse);
    });

    test('a line without its amount, read from the answer', () {
      final draft = TillDraft.fromJson({
        'receipt_id': 'r-1',
        'revision': 1,
        'totals': {'net_minor': '0', 'tax_minor': '0', 'gross_minor': '0', 'currency': 'EUR'},
        'lines': [
          {'label': 'a', 'commercial': {'quantity': '1', 'line_id': ids[0]}},
        ],
      });
      expect(draft.lines.single.hasAmount, isFalse);
      expect(tillDraftDescribes(draft, [_line('a')], lineIds: ids), isFalse);
    });

    test('a line without its quantity', () {
      expect(tillDraftDescribes(_draft([_priced(100, quantity: '', id: ids[0])]), [_line('a')], lineIds: ids), isFalse);
    });

    test('another currency', () {
      expect(tillDraftDescribes(_draft([_priced(100, id: ids[0])], currency: 'CHF'), [_line('a')], lineIds: ids, currency: 'EUR'), isFalse);
    });

    test('lines that do not add up to the total', () {
      expect(tillDraftDescribes(_draft([_priced(100, id: ids[0]), _priced(200, id: ids[1])], gross: 250), [_line('a'), _line('b')], lineIds: ids), isFalse);
    });

    test('a deposit brought back priced as sold', () {
      expect(tillDraftDescribes(_draft([_priced(-25, id: ids[0], returned: false)]), [_line('crate', returned: true)], lineIds: ids), isFalse);
    });
  });

  group('what describes it', () {
    test('a free item, at an amount of zero that the answer gave', () {
      expect(tillDraftDescribes(_draft([_priced(0, id: ids[0])]), [_line('sample')], lineIds: ids, currency: 'EUR'), isTrue);
    });

    test('one item in two lots, each answered under its own id, whatever the labels say', () {
      final basket = [_line('cheese', lot: lotA), _line('cheese', quantity: '2', lot: lotB)];
      expect(tillDraftDescribes(_draft([_priced(300, id: ids[0]), _priced(600, quantity: '2', id: ids[1])]), basket, lineIds: ids), isTrue);
    });

    test('a sale with its deposit, a deposit brought back, and a discounted line', () {
      final basket = [_line('beer'), _line('deposit'), _line('crate', returned: true), _line('bread', quantity: '2')];
      final four = tillLineIdsFor(_rid, 4)!;
      final draft = _draft([
        _priced(120, id: four[0]),
        _priced(25, id: four[1], returned: false),
        _priced(-150, id: four[2], returned: true),
        _priced(180, quantity: '2', id: four[3]),
      ]);
      expect(tillDraftDescribes(draft, basket, lineIds: four, currency: 'EUR'), isTrue);
    });

    test('an answer that names no ids is checked by position', () {
      expect(tillDraftDescribes(_draft([_priced(100), _priced(200)]), [_line('a'), _line('b')], lineIds: ids), isTrue);
    });
  });

  test('a mismatched answer leaves payment off and finalizes nothing; a right one on the retry enables it on the same basket', () async {
    final port = _Port();
    final session = TillSession(port: port, workspaceId: 'w', requestIds: () => _rid)..currency = 'EUR';
    addTearDown(session.dispose);
    var swapped = true;
    port.answer = (rid, lines) {
      final sent = tillLineIdsFor(rid, lines.length)!;
      final priced = [for (var i = 0; i < lines.length; i++) _priced(100 * (i + 1), id: sent[i])];
      return _draft(swapped ? priced.reversed.toList() : priced);
    };
    await session.add(itemId: 'a', name: 'A', unit: 'piece');
    swapped = false;
    await session.add(itemId: 'b', name: 'B', unit: 'piece');
    expect(session.state.value.draft, isNotNull, reason: 'two lines in order');
    swapped = true;
    await session.retry();
    expect(session.state.value.draft, isNull, reason: 'the swapped answer is not this basket\'s price');
    expect(session.state.value.problem, isA<TillDraftMismatch>());
    await session.payCash(1000);
    expect(port.finalizes, 0);
    expect(session.state.value.lines.map((l) => l.itemId), ['a', 'b'], reason: 'the basket stays as it was');

    swapped = false;
    await session.retry();
    expect(session.state.value.draft, isNotNull);
    expect(session.state.value.problem, isNull);
    expect(session.state.value.lines.map((l) => l.itemId), ['a', 'b']);
  });
}
