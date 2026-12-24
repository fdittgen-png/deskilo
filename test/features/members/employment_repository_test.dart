// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The employment of a member, as a page will read and change it: what the server's answer means, what each command sends,
// and the same rules in memory. No page yet.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/members/data/in_memory_employment_repository.dart';
import 'package:deskilo/features/members/data/supabase_employment_repository.dart';
import 'package:deskilo/features/members/domain/employment.dart';
import 'package:deskilo/features/members/domain/employment_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A refusal of the server with [code] and [detail].
Matcher _refused(String code, String detail) =>
    throwsA(isA<PostgrestException>().having((e) => '${e.code} ${e.details}', 'refusal', '$code $detail'));

/// The change of Emil's employment that follows [follows].
EmploymentChange _change(int follows, [String? requestId]) =>
    EmploymentChange(memberId: 'emil', follows: follows, requestId: requestId ?? 'request-$follows');

/// A term as the server writes it, from [from] on.
Map<String, Object?> _term(String? from, {int? amount, String standing = 'in_force'}) => {
  'term_id': 't1', 'revision': 2, 'valid_from': from, 'valid_until': '2026-04-01', 'monthly_amount_minor': amount,
  'currency_code': amount == null ? null : 'EUR', 'pay_basis': 'monthly', 'due_day': 28, 'employee_number': 'A-7',
  'standing': standing,
};

/// A server that answers every call with [answer] and keeps what it was sent in [sent].
SupabaseEmploymentRepository _server(Object? answer, List<(String, Map<String, Object?>)> sent) =>
    SupabaseEmploymentRepository(SupabaseClient('http://localhost', 'anon', httpClient: MockClient((request) async {
      sent.add((request.url.pathSegments.last, jsonDecode(request.body) as Map<String, Object?>));
      return http.Response(jsonEncode(answer), 200, request: request, headers: {'content-type': 'application/json'});
    })));

void main() {
  group('the answer', () {
    test('whoever reads the terms and not the account is told so by what is absent', () {
      final read = Employment.fromJson({
        'member_id': 'emil', 'account_given': true, 'revision': 2, 'employed': true,
        'terms': [_term(null), _term('2026-05-01', amount: 0, standing: 'coming'), _term('2026-06-01', standing: 'later')],
      });
      expect((read.revision, read.employed, read.accountGiven), (2, true, true));
      expect((read.accountRevision, read.account, read.history), (null, null, null));
      expect(read.terms!.first.validFrom, isNull, reason: 'employed, and nobody stated since when');
      expect(read.terms!.first.validUntil, DateTime(2026, 4));
      expect([for (final term in read.terms!) term.pay.monthlyAmountMinor], [null, 0, null], reason: 'none is not zero');
      expect([for (final term in read.terms!) term.standing],
          [EmploymentStanding.inForce, EmploymentStanding.coming, EmploymentStanding.unknown]);
    });

    test('whoever may read neither is told only whether an account is given', () {
      final read = Employment.fromJson(const {'member_id': 'emil', 'account_given': false});
      expect((read.accountGiven, read.revision, read.employed, read.terms), (false, null, null, null));
    });

    test('the history and an account that did not pass the check', () {
      final read = Employment.fromJson({
        'member_id': 'emil', 'account_given': true, 'revision': 1, 'employed': false, 'terms': <Object?>[],
        'history': [{..._term(null), 'state': 'withdrawn', 'changed_at': '2026-01-02T10:00:00Z', 'changed_by': null}],
        'account_revision': 1,
        'account': {'account_holder': 'Emil', 'iban': 'DE1', 'bic': '', 'validation': 'invalid', 'validation_detail': 'iban_format'},
      });
      expect((read.history!.single.withdrawn, read.history!.single.changedBy), (true, null));
      expect((read.account!.valid, read.account!.detail), (false, 'iban_format'));
    });
  });

  group('over the server', () {
    test('a term, an end and an account are sent with what they follow and their request', () async {
      final sent = <(String, Map<String, Object?>)>[];
      final server = _server({'member_id': 'emil', 'revision': 3, 'account_revision': 5}, sent);
      expect(await server.saveTerm('ws', _change(2), validFrom: DateTime(2026, 5), pay: const EmploymentPay(monthlyAmountMinor: 0)), 3);
      expect(await server.end('ws', _change(3), until: DateTime(2026, 6)), 3);
      expect(await server.saveAccount('ws', _change(4), holder: 'Emil', iban: 'FR76', bic: ''), 5);
      expect([for (final (name, _) in sent) name], ['employment_term_save_v1', 'employment_end_v1', 'employee_bank_save_v1']);
      for (final (_, body) in sent) {
        expect((body['p_workspace_id'], body['p_member_id']), ('ws', 'emil'));
      }
      expect([for (final (_, body) in sent) (body['p_follows'], body['p_request_id'])],
          [(2, 'request-2'), (3, 'request-3'), (4, 'request-4')]);
      final term = sent.first.$2;
      expect((term['p_valid_from'], term['p_valid_until'], term['p_monthly_amount_minor'], term['p_term_id']), ('2026-05-01', null, 0, null));
      expect(sent[1].$2['p_until'], '2026-06-01');
    });

    test('one member and everybody are asked of the same reader', () async {
      final sent = <(String, Map<String, Object?>)>[];
      final server = _server({'today': '2026-05-01', 'items': [{'member_id': 'emil', 'account_given': true}]}, sent);
      expect((await server.of('ws', 'emil')).memberId, 'emil');
      expect(await server.all('ws'), hasLength(1));
      expect([for (final (name, body) in sent) (name, body['p_member_id'])],
          [('employment_terms_v1', 'emil'), ('employment_terms_v1', null)]);
    });

    test('a refusal passes through as it came', () async {
      final server = SupabaseEmploymentRepository(SupabaseClient('http://localhost', 'anon',
          httpClient: MockClient((request) async => http.Response(
              jsonEncode({'code': DkCode.dko05, 'message': 'changed', 'details': 'employment_changed'}), 400, request: request))));
      await expectLater(server.end('ws', _change(1), until: DateTime(2026, 6)), _refused(DkCode.dko05, 'employment_changed'));
    });
  });

  group('in memory', () {
    late InMemoryEmploymentRepository kept;
    setUp(() => kept = InMemoryEmploymentRepository(
        now: () => DateTime.utc(2026, 5, 10, 9), today: () => DateTime(2026, 5, 10), currencyOf: (_) => 'EUR', author: 'owner',
        ibanProblem: (iban) => iban.startsWith('FR') ? null : 'iban_format'));

    test('a raise from a coming day ends the open terms before it, and only those', () async {
      expect(await kept.saveTerm('ws', _change(0), validFrom: DateTime(2026), pay: const EmploymentPay(monthlyAmountMinor: 100)), 1);
      expect(await kept.saveTerm('ws', _change(1), validFrom: DateTime(2026, 6)), 3);
      final read = await kept.of('ws', 'emil');
      expect([for (final term in read.terms!) (term.validUntil, term.standing, term.pay.currencyCode)], [
        (DateTime(2026, 6), EmploymentStanding.inForce, 'EUR'),
        (null, EmploymentStanding.coming, null),
      ]);
      await expectLater(kept.saveTerm('ws', _change(3), validFrom: DateTime(2026, 2), validUntil: DateTime(2026, 3)),
          _refused(DkCode.dko01, 'employment_overlap'));
      expect((await kept.all('ws')).single.history, isNull);
    });

    test('a request is written once, and a change that follows an earlier revision is refused', () async {
      final day = DateTime(2026);
      expect(await kept.saveTerm('ws', _change(0), validFrom: day), 1);
      expect(await kept.saveTerm('ws', _change(0), validFrom: day), 1);
      await expectLater(kept.saveTerm('ws', _change(0), validFrom: DateTime(2027)), _refused(DkCode.dkg07, 'request_changed'));
      await expectLater(kept.saveTerm('ws', _change(0, 'another'), validFrom: day), _refused(DkCode.dko05, 'employment_changed'));
      await expectLater(kept.saveTerm('ws', _change(1), validFrom: null), _refused(DkCode.dko01, 'employment_dates'));
      expect((await kept.of('ws', 'emil')).revision, 1);
    });

    test('an end takes back what would begin later', () async {
      await kept.saveTerm('ws', _change(0), validFrom: DateTime(2026));
      await kept.saveTerm('ws', _change(1), validFrom: DateTime(2026, 6));
      expect(await kept.end('ws', _change(3), until: DateTime(2026, 5, 10)), 5);
      final read = await kept.of('ws', 'emil');
      expect((read.employed, read.terms!.single.validUntil), (false, DateTime(2026, 5, 10)));
      expect(read.history!.first.withdrawn, isTrue);
      await expectLater(kept.end('ws', _change(5), until: DateTime(2026, 5, 10)), _refused(DkCode.dko01, 'employment_nothing_to_end'));
    });

    test('an account is kept with what the check said, and taken back', () async {
      expect(await kept.saveAccount('ws', _change(0), holder: 'Emil', iban: 'de 1', bic: ''), 1);
      final read = await kept.of('ws', 'emil');
      expect((read.accountGiven, read.account!.iban, read.account!.valid), (true, 'DE1', false));
      expect(await kept.saveAccount('ws', _change(1), holder: '', iban: '', bic: ''), 2);
      expect((await kept.of('ws', 'emil')).accountGiven, isFalse);
    });
  });
}
