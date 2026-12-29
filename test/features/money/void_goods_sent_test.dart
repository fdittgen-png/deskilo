// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a cancellation sends about the goods: exactly the answers given, and nothing at all where nobody was asked, for a server
// of before knows no such parameter. And what "with the customer" reads and drafts.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_goods_with_customer.dart';
import 'package:deskilo/features/money/data/supabase_invoice_action_commands.dart';
import 'package:deskilo/features/money/domain/goods_with_customer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A client that keeps what is sent and answers with [body] and [status].
({SupabaseClient client, List<http.Request> sent}) _server(Object? Function(http.Request request) body, {int status = 200}) {
  final sent = <http.Request>[];
  return (
    client: SupabaseClient(
      'http://localhost',
      'anon',
      httpClient: MockClient((request) async {
        sent.add(request);
        return http.Response(jsonEncode(body(request)), status, headers: {'content-type': 'application/json'}, request: request);
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    ),
    sent: sent,
  );
}

/// What was sent with [request].
Map<String, Object?> _sent(http.Request request) => (jsonDecode(request.body) as Map).cast<String, Object?>();

void main() {
  test('the answers are sent line by line, and without a question nothing is sent', () async {
    final s = _server((_) => {'pending': false});
    final port = SupabaseInvoiceActionCommands(s.client);
    await port.voidInvoice('inv-1', requestId: 'r-1', goods: const {'l-1': GoodsWhere.back, 'l-2': GoodsWhere.out});
    expect(_sent(s.sent.last)['p_goods'], [
      {'line_id': 'l-1', 'goods': 'back'},
      {'line_id': 'l-2', 'goods': 'out'},
    ]);
    await port.voidInvoice('inv-1', requestId: 'r-2');
    expect(_sent(s.sent.last).containsKey('p_goods'), isFalse);
  });

  test('a line with the customer is read with its movements', () async {
    final s = _server((_) => [
      {
        'invoice_id': 'inv-1', 'number': 'F-1', 'line_id': 'l-1', 'name': 'Mugs', 'quantity': '2.5', 'unit': 'pc',
        'on_delivery': true, 'since': '2026-12-01T10:00:00Z', 'movements': [{'movement_id': 'm-1', 'quantity': '2.5'}],
      },
    ]);
    final goods = (await SupabaseGoodsWithCustomer(s.client).ofCustomer('ws-1', 'mem-1'))!.single;
    expect((goods.quantity, goods.presumed, goods.movements.single), ('2.5', null, 'm-1'));
    expect(_sent(s.sent.single)['p_member_id'], 'mem-1');
  });

  test('a server without the list answers null, and a refusal stays one', () async {
    final before = _server((_) => {'code': PgCode.pgrstFunctionNotFound, 'message': 'Could not find the function public.goods_with_customer_v1', 'details': null, 'hint': null}, status: 404);
    expect(await SupabaseGoodsWithCustomer(before.client).ofInvoice('ws-1', 'inv-1'), isNull);
    final refusing = _server((_) => {'code': DkCode.dkg07, 'message': 'not allowed', 'details': null, 'hint': null}, status: 400);
    await expectLater(SupabaseGoodsWithCustomer(refusing.client).ofInvoice('ws-1', 'inv-1'), throwsA(isA<PostgrestException>()));
  });
}
