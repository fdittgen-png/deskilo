// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- a payment match's resolution travels as MatchResolution down to
// the data layer, which alone writes the name the server stores
// (`invoice_matches.resolution`, 0067 and 0331). The names below are the
// server's own, typed out here rather than read from the enum, so a renamed
// value is caught.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/money/data/supabase_bank_statement_repository.dart';
import 'package:deskilo/features/money/data/supabase_invoice_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _stored = {
  MatchResolution.exact: 'exact',
  MatchResolution.overCreditNote: 'over_credit_note',
  MatchResolution.overForced: 'over_forced',
  MatchResolution.underAccepted: 'under_accepted',
  MatchResolution.refunded: 'refunded',
};

/// A client that records each call to [rpc] and answers [reply].
(SupabaseClient, List<Map<String, dynamic>>) _client(String rpc, String reply) {
  final bodies = <Map<String, dynamic>>[];
  final client = SupabaseClient(
    'https://match.example',
    'sb_publishable_match',
    httpClient: MockClient((request) async {
      if (request.url.path == '/rest/v1/rpc/$rpc') {
        bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
      }
      return http.Response(reply, 200, request: request, headers: {'content-type': 'application/json'});
    }),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  return (client, bodies);
}

void main() {
  test('every resolution a command may send has the name the server stores', () {
    expect(MatchResolution.sendable.toSet(), _stored.keys.toSet());
    expect(MatchResolution.sendable, isNot(contains(MatchResolution.unknown)));
  });

  test('match_invoice receives the stored name of each resolution', () async {
    final (client, bodies) = _client('match_invoice', 'null');
    for (final r in MatchResolution.sendable) {
      await SupabaseInvoiceCommands(client).matchInvoice(
        invoiceId: 'inv-1',
        paymentLedgerId: 'pay-1',
        resolution: r,
        note: 'n',
      );
    }
    expect([for (final b in bodies) b['p_resolution']], [for (final r in MatchResolution.sendable) _stored[r]]);
  });

  test('a bank line is matched with the stored name and answers its status', () async {
    final (client, bodies) = _client('match_bank_line_v1', '{"status":"matched"}');
    final status = await SupabaseBankStatementRepository(client).matchLine(
      'line-1',
      invoiceId: 'inv-1',
      resolution: MatchResolution.underAccepted,
      note: 'first part',
    );
    expect(bodies.single['p_resolution'], 'under_accepted');
    expect(status, BankLineStatus.matched);
  });

  test('own money is booked with every parameter the function has no default for', () async {
    final (client, bodies) = _client('book_bank_line_v1', '{"status":"explained"}');
    await SupabaseBankStatementRepository(client).bookOwnMoney('line-1', note: 'n', requestId: 'r');
    final head = File('supabase/schema/functions/book_bank_line_v1.sql').readAsLinesSync().firstWhere((l) => l.startsWith('CREATE'));
    final needed = {
      for (final p in head.substring(head.indexOf('(') + 1, head.lastIndexOf(')')).split(', '))
        if (!p.contains(' DEFAULT ')) p.split(' ').first,
    };
    expect(needed, contains('p_category_id'));
    expect(bodies.single.keys, containsAll(needed));
    expect(bodies.single['p_own_money'], isTrue);
  });

  test('a status this build does not know is not a refusal: the match stands and the list is read again', () async {
    final (client, _) = _client('match_bank_line_v1', '{"status":"settled_elsewhere"}');
    final status = await SupabaseBankStatementRepository(client).matchLine(
      'line-1',
      invoiceId: 'inv-1',
      resolution: MatchResolution.exact,
      note: '',
    );
    expect(status, isNull);
  });

  test('a match the server refuses surfaces the refusal', () async {
    final client = SupabaseClient(
      'https://match.example',
      'sb_publishable_match',
      httpClient: MockClient(
        (request) async => http.Response(
          '{"code":"P0001","message":"amount does not exceed the invoice"}',
          400,
          request: request,
          headers: {'content-type': 'application/json'},
        ),
      ),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await expectLater(
      SupabaseInvoiceCommands(client).matchInvoice(
        invoiceId: 'inv-1',
        paymentLedgerId: 'pay-1',
        resolution: MatchResolution.overForced,
        note: 'kept',
      ),
      throwsA(isA<PostgrestException>()),
    );
  });
}
