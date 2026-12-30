// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order with a business on another server, as the server says it: both sides, every reason to look at it, and what counts
// for a document that was sent more than once.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/remote_order_commands.dart';
import 'package:deskilo/features/money/data/supabase_remote_order_repository.dart';
import 'package:deskilo/features/money/domain/remote_link.dart' show RemoteSide;
import 'package:deskilo/features/money/domain/remote_order.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// What the server answers for an order in [state] with [more].
Map<String, Object?> _json(String state, {String side = 'buyer', Map<String, Object?> more = const {}}) => {
  'id': 'r-$state',
  'side': side,
  'state': state,
  'name': 'Werkhof',
  'fingerprint': 'f',
  if (side == 'buyer') 'purchase_order_id': 'po' else 'sales_order_id': 'so',
  'sent_at': '2026-12-01T09:00:00Z',
  'terms': {
    'lines': [
      {'id': 'l1', 'description': 'Coffee', 'article_code': 'C-1'},
      {'id': 'l2', 'description': 'Mugs', 'article_code': ''},
    ],
  },
  ...more,
};

void main() {
  test('the status is asked for the documents shown, two hundred at a time; an older server gives its list', () async {
    final asked = <Map<String, Object?>>[];
    final orders = await _ofDocuments([for (var n = 0; n < 250; n++) 'd-$n'], asked);
    expect([for (final q in asked) (q['p_documents']! as List).length], [200, 50]);
    expect(orders, hasLength(2));
    asked.clear();
    expect(await _ofDocuments(const [], asked), isEmpty);
    expect(asked, isEmpty, reason: 'no document, no question');
    expect(await _ofDocuments(const ['o'], asked, older: true), hasLength(1));
    expect(asked.last.containsKey('p_documents'), isFalse);
  });

  test('the buyer reads what the supplier chose, line by line', () {
    final order = RemoteOrder.fromJson(_json('confirmed', more: {
      'acted_at': '2026-12-02T09:00:00Z',
      'answer': {
        'currency': 'EUR',
        'lines': [
          {'id': 'l2', 'choice': 'item', 'name': 'Mug', 'variant': 'large', 'code': 'M-2'},
        ],
      },
    }));
    expect(order.side, RemoteSide.buyer);
    expect(order.since, DateTime.utc(2026, 12, 2, 9));
    expect(order.chosenLines.single.choice!.item, 'Mug · large · M-2');
    expect(order.openLines, isEmpty);
  });

  test('the supplier has a line open until something is chosen for it', () {
    List<Object?> lines({bool chosen = false}) => [
      {'id': 'l1', 'item_id': 'i', 'why': <Object?>[]},
      {
        'id': 'l2',
        'why': ['variant_missing', 'something_new'],
        if (chosen) 'choice': {'choice': 'as_written', 'by': 'm'},
      },
    ];
    final open = RemoteOrder.fromJson(_json('open', side: 'seller', more: {'lines': lines()}));
    expect(open.openLines.single.doubts, [RemoteLineDoubt.variantMissing, RemoteLineDoubt.unknown]);
    final done = RemoteOrder.fromJson(_json('open', side: 'seller', more: {'lines': lines(chosen: true)}));
    expect(done.openLines, isEmpty);
    expect(done.chosenLines.single.choice!.asWritten, isTrue);
    expect(done.waitsForUs, isTrue);
  });

  test('every reason the server knows is a reason here, and a new one is said too', () {
    for (final reason in RemoteOrderCheck.values) {
      for (final word in reason.wires) {
        expect(RemoteOrder.fromJson(_json('check', more: {'reason': word})).reason, reason, reason: word);
      }
    }
    expect(RemoteOrder.fromJson(_json('check', more: {'reason': 'later'})).reason, RemoteOrderCheck.unknown);
    expect(RemoteOrder.fromJson(_json('check', more: {'reason': 'too_many_open_orders'})).reason, RemoteOrderCheck.enoughOpenOrders);
    expect(RemoteOrder.fromJson(_json('of_tomorrow')).state, RemoteOrderState.unknown);
  });

  test('of several rounds the one under way counts, else the last', () {
    final last = RemoteOrder.fromJson(_json('declined'));
    final live = RemoteOrder.fromJson(_json('received'));
    expect(remoteOrderOf([last, live], 'po'), live);
    expect(remoteOrderOf([last], 'po'), last);
    expect(remoteOrderOf([last], 'other'), isNull);
  });

  test('a server from before the exchange of orders has none; what a server refuses is not read as none', () async {
    expect((await _read([_json('received')])).single.state, RemoteOrderState.received);
    expect(await _read({'code': PgCode.pgrstFunctionNotFound, 'message': 'no function'}, status: 404), isEmpty);
    await expectLater(
      _read({'code': DkCode.dkn01, 'message': 'not allowed'}, status: 400),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn01)),
    );
  });

  test('a lost answer is not reached, not refused: the same request can go again', () async {
    final outcome = await RemoteOrderCommands(_Lost()).send('po', 'request');
    expect(outcome, isA<CommandUnreached<void>>());
  });
}

/// The orders as read from a server that answers [body] at [status].
Future<List<RemoteOrder>> _read(Object body, {int status = 200}) => SupabaseRemoteOrderRepository(
  SupabaseClient(
    'http://localhost',
    'anon',
    httpClient: MockClient(
      (request) async =>
          http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: request),
    ),
  ),
).of('ws');

/// The orders of the documents [ids], from a server that keeps what it was [asked] and does not know the question when [older].
Future<List<RemoteOrder>> _ofDocuments(List<String> ids, List<Map<String, Object?>> asked, {bool older = false}) =>
    SupabaseRemoteOrderRepository(
      SupabaseClient(
        'http://localhost',
        'anon',
        httpClient: MockClient((request) async {
          final question = jsonDecode(request.body) as Map<String, Object?>;
          asked.add(question);
          final refused = older && question.containsKey('p_documents');
          return http.Response(
            jsonEncode(
              refused
                  ? {'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function'}
                  : [
                      {'id': 'r-${asked.length}', 'side': 'seller', 'state': 'open', 'sent_at': '2026-12-01T10:00:00Z', 'sales_order_id': 'o'},
                    ],
            ),
            refused ? 404 : 200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      ),
    ).ofDocuments('ws', ids);

/// A server whose answer to a sent order is lost.
class _Lost implements RemoteOrderRepository {
  @override
  Future<void> send(String purchaseOrderId, String requestId) async => throw const TransportFailure('lost');

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
