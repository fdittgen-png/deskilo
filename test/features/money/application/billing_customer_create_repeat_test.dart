// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The create of a billing customer, repeated after an answer that never
// came. The server keeps no trace of a request, so the command decides
// before it sends: the same content, saved again by the same editor, is the
// customer the first save made when the business now holds one, and is sent
// again only when it holds none. What counts as "the same" is exact here:
// the thirteen fields as they are stored and the capacity, on a billing
// customer proper.
import 'dart:io';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/billing_customer_commands.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';

const _lumi = BillingPartyDraft(
  company: ' Atelier Lumi ',
  city: 'Pezenas',
  countryCode: 'fr',
);

/// Stores the create, then loses its answer when [loseAnswer] is set.
class _Customers extends FakeBillingCustomerRepository {
  bool loseAnswer = false;

  @override
  Future<String> create(
    String workspaceId,
    BillingPartyDraft draft, {
    String? capacity,
  }) async {
    final id = await super.create(workspaceId, draft, capacity: capacity);
    if (loseAnswer) {
      loseAnswer = false;
      throw const SocketException('the answer was lost');
    }
    return id;
  }
}

void main() {
  late _Customers repo;
  late BillingCustomerCommands commands;
  late BillingCustomerCreateAttempt attempt;

  setUp(() {
    repo = _Customers();
    commands = BillingCustomerCommands(repo);
    attempt = BillingCustomerCreateAttempt();
  });

  Future<CommandOutcome<String>> create(
    BillingPartyDraft draft, {
    String? capacity,
  }) => commands.create(_ws, draft, capacity: capacity, attempt: attempt);

  test('a first create is sent without reading the customers', () async {
    final outcome = await create(_lumi);

    expect(outcome, isA<CommandDone<String>>());
    expect(repo.calls, ['create']);
  });

  test('after a lost answer the same content is the customer that was made, '
      'typed spaces and the case of the country aside', () async {
    repo.loseAnswer = true;
    expect(await create(_lumi), isA<CommandUnreached<String>>());

    final again = await create(
      const BillingPartyDraft(
        company: 'Atelier Lumi',
        city: 'Pezenas ',
        countryCode: 'FR',
      ),
    );

    expect((again as CommandDone<String>).value, repo.of(_ws).single.subjectId);
    expect(repo.calls, ['create', 'fetch']);
  });

  test('after a create that never arrived, the same content is sent again',
      () async {
    repo.failNext = const SocketException('no connection');
    expect(await create(_lumi), isA<CommandUnreached<String>>());

    final again = await create(_lumi);

    expect(again, isA<CommandDone<String>>());
    expect(repo.of(_ws), hasLength(1));
    expect(repo.calls, ['create', 'fetch', 'create']);
  });

  test('other content after a lost answer is sent as another customer, and '
      'the first content is still recognised afterwards', () async {
    repo.loseAnswer = true;
    await create(_lumi);

    await create(const BillingPartyDraft(company: 'Atelier Lumi SARL'));
    expect(repo.of(_ws), hasLength(2));

    await create(_lumi);
    expect(repo.of(_ws), hasLength(2),
        reason: 'the first content was never answered: it is looked for');
  });

  test('one field apart is not the customer that was made', () async {
    repo
      ..seed(
        _ws,
        const BillingParty(
          subjectId: 'c-other',
          revision: 1,
          draft: BillingPartyDraft(
            company: 'Atelier Lumi',
            city: 'Pezenas',
            countryCode: 'FR',
            vatId: 'FR12345678901',
          ),
        ),
      )
      ..failNext = const SocketException('no connection');
    await create(_lumi);

    final again = await create(_lumi);

    expect((again as CommandDone<String>).value, isNot('c-other'));
    expect(repo.of(_ws), hasLength(2));
  });

  test('the capacity is part of what was asked for', () async {
    repo
      ..seed(
        _ws,
        const BillingParty(
          subjectId: 'c-consumer',
          revision: 1,
          capacity: 'consumer',
          draft: BillingPartyDraft(
            company: 'Atelier Lumi',
            city: 'Pezenas',
            countryCode: 'FR',
          ),
        ),
      )
      ..failNext = const SocketException('no connection');
    await create(_lumi, capacity: 'business');

    final again = await create(_lumi, capacity: 'business');

    expect((again as CommandDone<String>).value, isNot('c-consumer'));
    expect(repo.of(_ws).last.capacity, 'business');
  });

  test('a member with the same billing identity is not the customer',
      () async {
    repo
      ..seed(
        _ws,
        const BillingParty(
          subjectId: 'm-1',
          revision: 1,
          status: 'active',
          draft: BillingPartyDraft(
            company: 'Atelier Lumi',
            city: 'Pezenas',
            countryCode: 'FR',
          ),
        ),
      )
      ..failNext = const SocketException('no connection');
    await create(_lumi);

    final again = await create(_lumi);

    expect((again as CommandDone<String>).value, isNot('m-1'));
  });

  test('when the customers cannot be read, nothing is sent', () async {
    repo.loseAnswer = true;
    await create(_lumi);
    repo.calls.clear();
    repo.failNext = const SocketException('no connection');

    final again = await create(_lumi);

    expect(again, isA<CommandUnreached<String>>());
    expect(repo.calls, ['fetch']);
    expect(repo.of(_ws), hasLength(1));
    expect(await create(_lumi), isA<CommandDone<String>>());
    expect(repo.of(_ws), hasLength(1));
  });

  test('a refusal in the server\'s words settles the create: the next save '
      'is sent as it is', () async {
    repo.mayManage = () => false;
    final refused = await create(_lumi);
    expect(refused, isA<CommandRefused<String>>());

    repo
      ..mayManage = (() => true)
      ..calls.clear();
    await create(_lumi);

    expect(repo.calls, ['create']);
  });

  test('without an editor\'s memory a create is sent as before', () async {
    repo.loseAnswer = true;
    await commands.create(_ws, _lumi);
    await commands.create(_ws, _lumi);

    expect(repo.calls, ['create', 'create']);
  });
}
