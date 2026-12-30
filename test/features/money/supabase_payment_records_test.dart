// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refunds, disputes and fees of online payments through the real Supabase client over canned answers: a server without the
// function is asked for its reversed payments as the released apps ask, a refusal of a server that has it is passed on, and an
// answer goes out under the names the server reads.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_payment_gateway_repository.dart';
import 'package:deskilo/features/money/domain/payment_provider.dart';
import 'package:deskilo/features/money/domain/reported_payment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

import '../../helpers/content_range.dart';

const _read = '/rest/v1/rpc/payment_adjustments_v1';
const _table = '/rest/v1/payment_intents';

/// One payment as `payment_adjustments_v1` answers it, with one refund.
const _answer = {
  'id': 'pi-1', 'provider': 'stripe', 'reference': 'PAY-1', 'member_id': 'm-1', 'amount_cents': 10000, 'currency': 'EUR',
  'status': 'reversed', 'created_at': '2026-12-28T10:00:00Z', 'finances': true, 'choices': null,
  'records': [
    {
      'id': 'r-1', 'kind': 'refund', 'amount_cents': 2000, 'currency': 'EUR', 'state': 'done', 'day': '2027-01-03T10:00:00Z',
      'reported_at': '2027-01-03T10:00:00Z', 'holds': true, 'waits': true, 'answers': <Object?>[],
    },
  ],
};

/// The reversed payment as its table gives it.
const _row = {
  'id': 'pi-1', 'member_id': 'm-1', 'provider': 'stripe', 'order_id': 'cs_1', 'period': '2026-12', 'amount_cents': 10000,
  'currency': 'EUR', 'status': 'reversed', 'created_at': '2026-12-28T10:00:00Z', 'reference': 'PAY-1',
  'reversed_at': '2027-01-03T10:00:00Z', 'reversal_reason': 'refund',
};

/// The repository over a server that answers each path with [answers]; the requests are added to [asked].
SupabasePaymentGatewayRepository _over(Map<String, (int, Object?)> answers, List<http.Request> asked) => SupabasePaymentGatewayRepository(
  SupabaseClient('http://localhost', 'key', httpClient: MockClient((request) async {
    asked.add(request);
    final (status, body) = answers[request.url.path]!;
    return http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json', if (body is List) ...contentRange(body.length)},
      request: request,
    );
  })),
);

/// What PostgREST answers for a function the server does not have.
const _unknown = (404, {'code': PgCode.pgrstFunctionNotFound, 'message': 'Could not find the function'});

void main() {
  test('a server without the records: the reversed payments wait as before, and no page or list breaks', () async {
    final asked = <http.Request>[];
    final repository = _over({_read: _unknown, _table: (200, [_row])}, asked);
    final waiting = await repository.fetchWaitingReports('ws-1');
    expect(waiting.older!.single.id, 'pi-1');
    expect(waiting.count, 1);
    expect(waiting.payments, isEmpty);
    final released = asked.last.url;
    expect(released.queryParameters['status'], 'eq.reversed');
    expect(released.queryParameters['reversal_reviewed_at'], 'is.null');
    expect(await repository.fetchPaymentReports('ws-1'), isEmpty);
    expect(await repository.fetchPaymentReport('ws-1', 'pi-1'), isNull);
  });

  test('a server with the records is asked once and never for its table', () async {
    final asked = <http.Request>[];
    final repository = _over({_read: (200, [_answer])}, asked);
    final waiting = await repository.fetchWaitingReports('ws-1');
    expect((waiting.older, waiting.count), (null, 1));
    expect(waiting.payments.single.remainder.leftCents, 8000);
    expect(asked.map((r) => r.url.path), [_read]);
  });

  test('a refusal and a gateway without an answer are no older server', () async {
    for (final refused in [(403, {'code': DkCode.dkn01, 'message': 'no'}), (502, {'message': 'bad gateway'})]) {
      final asked = <http.Request>[];
      await expectLater(_over({_read: refused}, asked).fetchWaitingReports('ws-1'), throwsA(isA<PostgrestException>()));
      expect(asked.map((r) => r.url.path), everyElement(_read));
    }
  });

  test('payouts asked for on a chosen date are refused with the code the app has plain words for', () async {
    final repository = _over({'/functions/v1/mollie-settlements': (409, {'error': 'chosen_date', 'code': DkCode.dkt05})}, []);
    await expectLater(
      repository.fetchProviderSettlements('ws-1', PaymentProvider.mollie),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkt05)),
    );
  });

  test('an answer names the record, the state it was given in, and only what was chosen', () async {
    final asked = <http.Request>[];
    const say = '/rest/v1/rpc/payment_adjustment_say_v1';
    final repository = _over({_read: (200, [_answer]), say: (200, _answer)}, asked);
    final record = (await repository.fetchPaymentReport('ws-1', 'pi-1'))!.records.single;
    await repository.sayWhatItWas(
      record,
      const AdjustmentStatement(what: AdjustmentWhat.refund, refundId: 'rf-1', creditNoteId: 'left over', sentence: 'left over', owes: OwesAgain.undecided),
    );
    expect(jsonDecode(asked.last.body), {
      'p_adjustment_id': 'r-1', 'p_what': 'refund', 'p_seen_state': 'done', 'p_refund_id': 'rf-1', 'p_owes': 'undecided',
    });
  });
}
