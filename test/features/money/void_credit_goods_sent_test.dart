// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the cancellation of a credit note sends about its goods, in words of its own, and how the list it asks from is read.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_credit_note_goods.dart';
import 'package:deskilo/features/money/data/supabase_invoice_action_commands.dart';
import 'package:deskilo/features/money/domain/credit_note_goods.dart';
import 'package:deskilo/features/money/domain/goods_with_customer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A client that keeps what is sent in [sent] and answers with [body] and [status].
SupabaseClient _server(Object? body, {int status = 200, List<Map<String, Object?>>? sent}) => SupabaseClient(
  'http://localhost',
  'anon',
  httpClient: MockClient((request) async {
    sent?.add((jsonDecode(request.body) as Map).cast<String, Object?>());
    return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: request);
  }),
  authOptions: const AuthClientOptions(autoRefreshToken: false),
);

void main() {
  test('the answers of a credit note are sent in their own words, those of an invoice in theirs', () async {
    final sent = <Map<String, Object?>>[];
    final port = SupabaseInvoiceActionCommands(_server({'pending': false}, sent: sent));
    await port.voidInvoice(
      'cn-1',
      requestId: 'r-1',
      creditGoods: const {'l-1': CreditGoodsWhere.here, 'l-2': CreditGoodsWhere.gone},
    );
    await port.voidInvoice('inv-1', requestId: 'r-2', goods: const {'l-1': GoodsWhere.back});
    await port.voidInvoice('cn-1', requestId: 'r-3');
    expect(sent[0]['p_goods'], [
      {'line_id': 'l-1', 'goods': 'here'},
      {'line_id': 'l-2', 'goods': 'gone'},
    ]);
    expect(sent[1]['p_goods'], [
      {'line_id': 'l-1', 'goods': 'back'},
    ]);
    expect(sent[2].containsKey('p_goods'), isFalse);
  });

  test('the answers of both documents at once are never sent', () async {
    final sent = <Map<String, Object?>>[];
    final port = SupabaseInvoiceActionCommands(_server({'pending': false}, sent: sent));
    await expectLater(
      port.voidInvoice(
        'cn-1',
        requestId: 'r-1',
        goods: const {'l-1': GoodsWhere.back},
        creditGoods: const {'l-1': CreditGoodsWhere.here},
      ),
      throwsA(isA<AssertionError>()),
    );
    expect(sent, isEmpty);
  });

  test('a line is read with its place, whether it may go again and its closed order', () async {
    final sent = <Map<String, Object?>>[];
    final read = await SupabaseCreditNoteGoods(
      _server([
        {
          'line_id': 'l-1',
          'name': 'Mugs',
          'quantity': '2.5',
          'unit': 'pc',
          'place': 'Shelf 1',
          'may_go_again': true,
          'closed_order': 'O-7',
        },
        {'line_id': 'l-2', 'name': 'Tea', 'quantity': '1', 'unit': '', 'place': '', 'may_go_again': false},
      ], sent: sent),
    ).ofCreditNote('ws-1', 'cn-1');
    expect(sent.single, {'p_workspace_id': 'ws-1', 'p_invoice_id': 'cn-1'});
    final [mugs, tea] = read!;
    expect((mugs.quantity, mugs.place, mugs.mayGoAgain, mugs.closedOrder), ('2.5', 'Shelf 1', true, 'O-7'));
    expect((tea.lineId, tea.mayGoAgain, tea.closedOrder), ('l-2', false, null));
  });

  test('a server without the list answers null, and a refusal stays one', () async {
    final before = _server({
      'code': PgCode.pgrstFunctionNotFound,
      'message': 'Could not find the function public.credit_note_goods_v1',
      'details': null,
      'hint': null,
    }, status: 404);
    expect(await SupabaseCreditNoteGoods(before).ofCreditNote('ws-1', 'cn-1'), isNull);
    final refusing = _server({'code': DkCode.dkg07, 'message': 'not allowed', 'details': null, 'hint': null}, status: 400);
    await expectLater(
      SupabaseCreditNoteGoods(refusing).ofCreditNote('ws-1', 'cn-1'),
      throwsA(isA<PostgrestException>()),
    );
  });
}
