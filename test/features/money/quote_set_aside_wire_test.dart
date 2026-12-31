// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Setting a quote aside over the wire: what is asked, what a refusal names, and what a quote says of it, also one of a
// server that does not know it.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/customer_quote_commands.dart';
import 'package:deskilo/features/money/data/supabase_customer_quote_repository.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/quote_kept_by.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The commands over a server that answers every request with [status] and [answer]; [asked] keeps what was sent.
CustomerQuoteCommands _over(Object? answer, {int status = 200, List<(String, Object?)>? asked}) =>
    CustomerQuoteCommands(SupabaseCustomerQuoteRepository(SupabaseClient(
      'http://localhost',
      'key',
      httpClient: MockClient((request) async {
        asked?.add((request.url.pathSegments.last, jsonDecode(request.body)));
        return http.Response(jsonEncode(answer), status, request: request, headers: {'content-type': 'application/json'});
      }),
    )));

/// The refusal with [code] and [details], as the command gives it on.
Future<QuoteRefusal> _refusal(String code, String? details) async {
  final outcome = await _over({'message': 'no', 'code': code, 'details': details}, status: 400).setAside('w-1', 'q-1', reason: 'x');
  return ((outcome as CommandRefused).refusal as Refusal).cause! as QuoteRefusal;
}

/// A quote as the server answers it, with what [more] adds.
CustomerQuote _quote(String status, Map<String, Object?> more) => CustomerQuote.fromJson({
  'quote_id': 'q-1',
  'subject_id': 'c-1',
  'reference': 'QUO-0001',
  'status': status,
  'expired': false,
  'revisions': const <Object?>[],
  ...more,
});

void main() {
  test('the reason is sent, and the unfinished invoice goes only when that is said', () async {
    final asked = <(String, Object?)>[];
    final commands = _over({
      'quote_id': 'q-1',
      'status': 'cancelled',
      'at': '2026-12-30T10:00:00Z',
      'reason': 'Moved away',
      'replayed': false,
    }, asked: asked);
    expect(await commands.setAside('w-1', 'q-1', reason: 'Moved away'), isA<CommandDone<void>>());
    await commands.setAside('w-1', 'q-1', reason: 'Moved away', dropDrafts: true);
    expect(asked.map((a) => a.$1), everyElement('set_aside_customer_quote_v1'));
    expect(asked.first.$2, {
      'p_workspace_id': 'w-1',
      'p_quote_id': 'q-1',
      'p_reason': 'Moved away',
      'p_drop_drafts': false,
    });
    expect((asked.last.$2! as Map)['p_drop_drafts'], isTrue);
  });

  test('the refusals name the field, or what stands and its page', () async {
    final reason = await _refusal(DkCode.dkq06, '{"field": "reason"}');
    expect(reason.kind, QuoteRefusalKind.incomplete);
    expect(reason.missing, ['reason']);
    final order = await _refusal(DkCode.dkq26, '{"reason": "order", "order_id": "o-1", "reference": "ORD-1"}');
    expect((order.kept, order.keptId), (QuoteKeptBy.order, 'o-1'));
    expect((await _refusal(DkCode.dkq03, null)).kind, QuoteRefusalKind.state);
  });

  test('a quote says when and why it was set aside, and an older server says nothing of it', () {
    final aside = _quote('cancelled', {
      'set_aside': {'at': '2026-12-30T10:00:00Z', 'reason': 'Moved away'},
    });
    expect(aside.setAside!.reason, 'Moved away');
    expect(aside.setAside!.at.toUtc(), DateTime.utc(2026, 12, 30, 10));
    expect(aside.canBeSetAside, isFalse);
    expect(_quote('accepted', {'set_aside': null}).canBeSetAside, isTrue);
    expect(_quote('accepted', const {}).canBeSetAside, isFalse);
    expect(_quote('sent', {'set_aside': null}).canBeSetAside, isFalse);
  });
}
