// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4641 -- the create of a billing customer, repeated after an answer that never came. The server makes one customer
// per request id (1099); the editor keeps one id per content it asked for. So the same content saved again is the same
// request and is answered with the customer the first save made; other content is another request; the same id with
// other content is refused. What counts as "the same" is what is stored: the thirteen fields trimmed, the country in
// capitals, and the capacity.
import 'dart:io';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/billing_customer_commands.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';

const _lumi = BillingPartyDraft(company: ' Atelier Lumi ', city: 'Pezenas', countryCode: 'fr');

void main() {
  late FakeBillingCustomerRepository repo;
  late BillingCustomerCommands commands;
  late BillingCustomerCreateAttempt attempt;

  setUp(() {
    repo = FakeBillingCustomerRepository();
    commands = BillingCustomerCommands(repo);
    attempt = BillingCustomerCreateAttempt();
  });

  Future<CommandOutcome<String>> create(BillingPartyDraft draft, {String? capacity}) =>
      commands.create(_ws, draft, capacity: capacity, attempt: attempt);

  test('a create that arrived and whose answer was lost, saved again, is the customer it made', () async {
    repo.loseNextAnswer = const SocketException('the answer was lost');
    expect(await create(_lumi), isA<CommandUnreached<String>>());

    final again = await create(
      const BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas ', countryCode: 'FR'),
    );

    expect((again as CommandDone<String>).value, repo.of(_ws).single.subjectId,
        reason: 'typed spaces and the case of the country are the same request');
    expect(repo.calls, ['create', 'create'], reason: 'nothing is read to find it');
  });

  test('a create that never arrived, saved again, makes the customer once', () async {
    repo.failNext = const SocketException('no connection');
    expect(await create(_lumi), isA<CommandUnreached<String>>());

    expect(await create(_lumi), isA<CommandDone<String>>());
    expect(repo.of(_ws), hasLength(1));
  });

  test('other content after a lost answer is another customer, and the first content is still the first request',
      () async {
    repo.loseNextAnswer = const SocketException('the answer was lost');
    await create(_lumi);

    await create(const BillingPartyDraft(company: 'Atelier Lumi SARL'));
    expect(repo.of(_ws), hasLength(2));

    await create(_lumi);
    expect(repo.of(_ws), hasLength(2), reason: 'the first content keeps its request id');
  });

  test('the capacity is part of the request', () async {
    repo.loseNextAnswer = const SocketException('the answer was lost');
    await create(_lumi, capacity: 'consumer');

    await create(_lumi, capacity: 'business');

    expect(repo.of(_ws).map((p) => p.capacity), ['consumer', 'business']);
  });

  test('a refusal in the server\'s words makes nothing: the same content saved again is sent and made', () async {
    repo.mayManage = () => false;
    final refused = await create(_lumi);
    expect((refused as CommandRefused<String>).refusal.cause, isA<BillingCustomerRefusal>());
    expect(repo.of(_ws), isEmpty);

    repo.mayManage = () => true;
    expect(await create(_lumi), isA<CommandDone<String>>());
    expect(repo.of(_ws), hasLength(1));
  });

  test('a request id that holds another customer is refused and makes nothing', () async {
    await repo.create(_ws, _lumi, requestId: 'r-1');

    await expectLater(
      repo.create(_ws, const BillingPartyDraft(company: 'Atelier Sol'), requestId: 'r-1'),
      throwsA(isA<BillingCustomerRefusal>().having((r) => r.kind, 'kind', BillingCustomerRefusalKind.other)),
    );
    expect(repo.of(_ws), hasLength(1));
  });

  test('without an editor\'s memory each create is a request of its own', () async {
    await commands.create(_ws, _lumi);
    await commands.create(_ws, _lumi);

    expect(repo.of(_ws), hasLength(2));
  });
}
