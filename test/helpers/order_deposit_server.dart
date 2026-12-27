// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server that holds one confirmed order and its deposits: it answers the calls of the app over HTTP, so that a test of
// the order's page also proves the names and the parameters of what is sent.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One call the app made: the function's name and its parameters.
typedef ServerCall = ({String name, Map<String, Object?> body});

/// What the server says to one call: the status and the body.
typedef ServerAnswer = (int status, Object? body);

/// The order `o-1` of the customer `c-1` over 1,200.00, as its server answers it.
class OrderDepositServer {
  /// The payment part of the order; a server without `deposits` in it is an older one.
  Map<String, Object?> payment = depositPayment();

  /// The order's own state.
  String status = 'confirmed';

  /// Every call so far, in order.
  final calls = <ServerCall>[];

  /// The answers by function; the order itself is answered from [payment] and [status].
  final answers = <String, FutureOr<ServerAnswer> Function(Map<String, Object?> body)>{};

  /// The client the app's repositories take.
  late final client = SupabaseClient(
    'http://localhost:54321',
    'anon',
    httpClient: MockClient(_answer),
    // no session is kept: its timer would outlive the test
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  /// The calls of the function [name].
  List<Map<String, Object?>> sent(String name) => [
    for (final call in calls)
      if (call.name == name) call.body,
  ];

  Future<http.Response> _answer(http.Request request) async {
    final name = request.url.pathSegments.last;
    final body = (jsonDecode(request.body) as Map).cast<String, Object?>();
    calls.add((name: name, body: body));
    final ServerAnswer answer = name == 'customer_order_v1'
        ? (200, _order())
        : await (answers[name]?.call(body) ?? refusal(PgCode.pgrstFunctionNotFound, status: 404));
    return http.Response(jsonEncode(answer.$2), answer.$1, request: request, headers: {'content-type': 'application/json'});
  }

  Map<String, Object?> _order() => {
    'order_id': 'o-1',
    'subject_id': 'c-1',
    'reference': 'SO-1',
    'status': status,
    'revisions': [
      {
        'revision': 1,
        'status': 'confirmed',
        'draft_version': 1,
        'ordered_on': '2026-12-14',
        'lines': <Object?>[],
        'totals': {'total_cents': 120000, 'currency': 'EUR', 'vat_totals': <Object?>[]},
      },
    ],
    'payment': payment,
  };
}

/// The answer that never comes back.
Never lostAnswer() => throw http.ClientException('the connection was lost');

/// A refusal with [code]; its [details] are the server's own words, or an object it writes as text.
ServerAnswer refusal(String code, {Object? details, int status = 400}) => (
  status,
  {
    'code': code,
    'message': 'refused',
    'details': details is Map ? jsonEncode(details) : details,
    'hint': null,
  },
);

/// The payment of an order whose payments make deposit invoices, with [deposits], the payments [missing] theirs, what
/// waits for its confirmation in [pending], and what is a credit of the customer in [advance].
Map<String, Object?> depositPayment({
  List<Map<String, Object?>> deposits = const [],
  List<Map<String, Object?>> missing = const [],
  int pending = 0,
  int advance = 0,
  bool applies = true,
}) => {
  'state': 'none',
  'advance_minor': advance,
  'advance_pending_minor': pending,
  'advances': <Object?>[],
  'deposits': deposits,
  'deposits_missing': missing,
  'deposits_apply': applies,
};

/// A deposit invoice as the order's reader names it: 300.00 with 50.00 VAT unless told otherwise.
Map<String, Object?> depositRow(String id, {int amount = 30000, int vat = 5000, int due = 0, bool fromPayment = true}) => {
  'invoice_id': id,
  'number': 'A-${id.split('-').last}',
  'amount_minor': amount,
  'vat_minor': vat,
  'due_minor': due,
  'from_payment': fromPayment,
  'asked_on': '2026-12-20',
};
