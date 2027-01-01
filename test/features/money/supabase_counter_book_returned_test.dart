// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5918 -- the list of receipts asks the server how much of a correction was taken back already: for the corrections only,
// in the unit of the line, and a server that does not answer costs the hint and never the list.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/features/money/data/supabase_counter_book.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, Object?> _receipt(String id, String kind, {String? corrects}) => {
  'id': id,
  'kind': kind,
  'state': 'finalized',
  'currency': 'EUR',
  'total_minor': 1500,
  'tax_minor': 250,
  'revision': 1,
  'number': id,
  'finalized_at': '2026-12-01T10:00:00Z',
  'corrects_receipt_id': corrects,
  'till_session_id': null,
  'frozen': <String, Object?>{},
};

Map<String, Object?> _line(String id, String receipt) => {
  'id': id,
  'receipt_id': receipt,
  'line_no': 1,
  'corrects_line_id': null,
  'gross_minor': 1500,
  'frozen': {
    'label': 'Mug',
    'supply': 'goods',
    'commercial': {'quantity': '3', 'unit': {'code': 'pc'}},
  },
};

/// The list as the app reads it, the question about what came back answered by [back], and what was asked.
Future<({CounterBook book, List<Object?> asked, List<String> paths})> _read(http.Response Function(http.Request) back, {bool corrected = true}) async {
  final asked = <Object?>[];
  final paths = <String>[];
  final client = SupabaseClient(
    'https://dev.invalid',
    'sb_publishable_test',
    httpClient: MockClient((r) async {
      paths.add(r.url.pathSegments.last);
      if (r.url.path.endsWith('/rpc/counter_goods_taken_back_v1')) {
        asked.add(jsonDecode(r.body));
        return back(r);
      }
      final rows = switch (r.url.pathSegments.last) {
        'counter_receipts' => [if (corrected) _receipt('k-1', 'correction', corrects: 'r-1'), _receipt('r-1', 'sale')],
        'counter_receipt_lines' => [if (corrected) _line('l-k', 'k-1'), _line('l-r', 'r-1')],
        _ => const <Object?>[],
      };
      return http.Response(jsonEncode(rows), 200, headers: {'content-type': 'application/json', 'content-range': '0-${rows.length}/${rows.length}'}, request: r);
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return (book: await SupabaseCounterBook(client).book('ws-1'), asked: asked, paths: paths);
}

http.Response Function(http.Request) _answer(Object body, [int status = 200]) =>
    (r) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: r);

void main() {
  test('one of three came back: the correction offers two, and only the correction was asked about', () async {
    final read = await _read(_answer([{'line_id': 'l-k', 'quantity': '1'}]));
    final correction = read.book.byId('k-1')!;
    expect(correction.returnLeft(correction.lines.single), '2');
    expect(read.asked, [
      {'p_workspace_id': 'ws-1', 'p_correction_ids': ['k-1']},
    ]);
    expect(read.paths, isNot(contains('stock_movements')), reason: 'a movement counts in the unit of the stock');
  });

  test('half a box that came back is taken off as it is', () async {
    final read = await _read(_answer([{'line_id': 'l-k', 'quantity': '0.5'}]));
    final correction = read.book.byId('k-1')!;
    expect(correction.returnLeft(correction.lines.single), '2.5');
  });

  test('a list without a correction asks nothing', () async {
    final read = await _read(_answer(const <Object?>[]), corrected: false);
    expect(read.book.receipts, hasLength(1));
    expect(read.asked, isEmpty);
  });

  test('nobody may be told, or the server does not know the question: the list stands and offers the whole quantity', () async {
    for (final answer in [
      _answer(const <Object?>[]),
      _answer({'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function'}, 404),
    ]) {
      final read = await _read(answer);
      final correction = read.book.byId('k-1')!;
      expect(read.book.receipts, hasLength(2));
      expect(correction.returnLeft(correction.lines.single), '3');
    }
  });

  test('the Demo says the same: one of three came back, two are offered', () async {
    final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
    final draft = await till.draft('ws-1', requestId: 'r', lines: const [TillLine(itemId: 'demo-item-milk', name: 'Oat milk', quantity: '3', unit: 'l')]);
    await till.finalize('ws-1', requestId: 'r-f', receiptId: draft.receiptId, expectedRevision: draft.revision, tenders: [TillTender(kind: 'cash', amountMinor: draft.totals.grossMinor)]);
    final sold = (await till.book('ws-1')).byId(draft.receiptId)!.lines.single;
    await till.correct('ws-1', requestId: 'r-c', originalId: draft.receiptId, lines: [CounterBookQuantity(lineId: sold.id, quantity: '3')], reason: 'Too much');
    CounterBookReceipt correction(CounterBook book) => book.receipts.singleWhere((r) => r.isCorrection);
    final credited = correction(await till.book('ws-1'));
    expect(credited.returnLeft(credited.lines.single), '3');
    await till.returnGoods('ws-1', requestId: 'r-b', correctionId: credited.id, lines: [CounterBookQuantity(lineId: credited.lines.single.id, quantity: '1')]);
    final after = correction(await till.book('ws-1'));
    expect(after.returnLeft(after.lines.single), '2');
  });
}
