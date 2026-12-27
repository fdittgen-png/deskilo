// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-f -- money received and not assigned is ONE answer: one definition
// of what is left of a payment (the parts the junction settles, the credits
// moved away), one read of the workspace's ledger, and one rule
// of who holds money, from which the home's count and Payments to match both
// come.

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/parties/joined_records.dart';
import 'package:deskilo/features/money/application/payment_candidates.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/money/application/unassigned_money.dart';
import 'package:deskilo/features/money/domain/credit_move.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/providers/credit_move_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show joinedRecordsProvider;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerEntry _pay(
  String id, {
  String member = 'anna',
  int cents = 12000,
  String period = '2026-03',
  LedgerCategory category = LedgerCategory.payment,
}) => LedgerEntry(
  id: id,
  memberId: member,
  kind: LedgerKind.credit,
  category: category,
  amountCents: cents,
  description: 'Transfer',
  period: period,
  createdAt: DateTime(2026, 3, 20),
  occurredOn: DateTime(2026, 3, 18),
);

PaymentLeft _left(String id, {String member = 'anna', int cents = 12000}) =>
    PaymentLeft.of(_pay(id, member: member, cents: cents), PaymentUse.none);

Receivable _inv(
  String id, {
  String customer = 'anna',
  int open = 12000,
  String currency = 'EUR',
}) => Receivable(
  invoiceId: id,
  customerId: customer,
  customerName: customer,
  number: 'INV-$id',
  currency: currency,
  totalMinor: open,
  openMinor: open,
  issuedOn: DateTime(2026, 5),
  stage: ReceivableStage.open,
);

/// The ledger, the junction and the moved credits as the server holds them;
/// it counts every ledger read.
class _Repo extends DemoMoney {
  int workspaceReads = 0;
  int memberReads = 0;
  List<(String, int)> junction = [];
  Set<String> waiting = {};

  @override
  DemoMemberAccountQueries get accountQueries => _accountQueries;
  late final _accountQueries = _RepoAccountQueries(this);

  @override
  DemoInvoiceQueries get invoiceQueries => _invoiceQueries;
  late final _invoiceQueries = _RepoInvoiceQueries(this);
}

class _RepoAccountQueries extends DemoMemberAccountQueries {
  _RepoAccountQueries(this._o) : super(_o);
  final _Repo _o;

  @override
  Future<List<LedgerEntry>> fetchWorkspaceLedger(String workspaceId) async {
    _o.workspaceReads++;
    return List.of(_o.ledger);
  }

  @override
  Future<List<LedgerEntry>> fetchLedger(String memberId, {Set<String> joined = const {}}) async {
    _o.memberReads++;
    return [
      for (final e in _o.ledger)
        if (e.memberId == memberId) e,
    ];
  }
}

class _RepoInvoiceQueries extends DemoInvoiceQueries {
  _RepoInvoiceQueries(this._o) : super(_o);
  final _Repo _o;

  @override
  Future<List<(String, int)>> fetchConsumedPaymentIds(
    String workspaceId,
  ) async => _o.junction;

  @override
  Future<Set<String>> fetchWaitingCreditIds(String workspaceId) async => _o.waiting;
}

class _Moves implements CreditMoveRepository {
  Set<String> moved = {};

  @override
  Future<Set<String>> fetchMovedCreditIds(String workspaceId) async => moved;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Repo repo;
  late _Moves moves;

  setUp(() {
    repo = _Repo();
    moves = _Moves();
  });

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [
        joinedRecordsProvider.overrideWith((ref) async => JoinedRecords.none),
        invoicesProvider.overrideWith((ref) async => const <Invoice>[]),
        invoiceMatchesProvider.overrideWith(
          (ref) async => const <String, InvoiceMatch>{},
        ),
        invoiceRemindersProvider.overrideWith(
          (ref) async => const <String, ({int count, DateTime last})>{},
        ),
        invoicingBusinessProvider.overrideWith(
          (ref) => (
            id: 'ws-1',
            currency: 'EUR',
            country: 'FR',
            dayOf: (DateTime d) => DateTime(d.year, d.month, d.day),
          ),
        ),
        invoiceQueriesProvider.overrideWithValue(repo.invoiceQueries),
        memberAccountQueriesProvider.overrideWithValue(repo.accountQueries),
        creditMoveRepositoryProvider.overrideWithValue(moves),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<UnassignedMoney> read(ProviderContainer c) {
    c.listen(unassignedMoneyProvider, (_, _) {});
    return c.read(unassignedMoneyProvider.future);
  }

  test('a payment of an aggregate match and a credit moved away are not '
      'money received and not assigned', () async {
    repo.ledger.addAll([
      _pay('aggregate'),
      _pay('moved'),
      _pay('free', member: 'ben'),
    ]);
    repo.junction = [('aggregate', 12000)];
    moves.moved = {'moved'};
    final money = await read(container());
    final receivables = [_inv('a1'), _inv('b1', customer: 'ben')];
    expect(money.paymentsOf.keys, ['ben']);
    expect(money.creditOf('anna'), {'EUR': 0}, reason: 'read, and zero');
    expect(money.holdersAmong(receivables), {'ben'});
  });

  test('a payment partly used is offered with what is left, a fully used one '
      'and one only named by an aggregate match are not / are free', () async {
    repo.ledger.addAll([
      _pay('part'),
      _pay('full', member: 'ben', cents: 5000),
      _pay('latest', member: 'cleo', cents: 7000),
    ]);
    repo.junction = [('part', 4000), ('part', 3000), ('full', 5000)];
    final money = await read(container());
    expect(money.paymentsOf.keys.toSet(), {'anna', 'cleo'});
    expect(money.paymentsOf['anna']!.single.leftCents, 5000);
    expect(money.creditOf('anna'), {'EUR': 5000});
    // 'latest' has no junction row: free with its whole amount.
    expect(money.creditOf('cleo'), {'EUR': 7000});
    final rows = money.toMatch([_inv('a1', open: 5000)]);
    expect(rows.single.payment.leftCents, 5000);
    expect(rows.single.candidates.single.fit.name, 'exact');
  });

  test('the use of a payment: unused, partly used, fully used, moved', () {
    final use = paymentUseOf(
      junction: [('a', 100), ('a', 200), ('b', 1000)],
      moved: {'m'},
      waiting: const {'w'},
    );
    expect(use.remainingOf(_pay('free', cents: 1000)), 1000);
    expect(use.remainingOf(_pay('a', cents: 1000)), 700);
    expect(use.remainingOf(_pay('b', cents: 1000)), 0);
    expect(use.remainingOf(_pay('m', cents: 1000)), 0);
    expect(use.remainingOf(_pay('w', cents: 1000)), 1000, reason: 'it waits, and it is on the account');
  });

  test('a credit that waits for an approval is in the balance and is offered '
      'nowhere; once approved it is offered', () async {
    repo.ledger.addAll([
      _pay('kept', cents: 3000, category: LedgerCategory.adjustment),
      _pay('benkept', member: 'ben', cents: 3000, category: LedgerCategory.adjustment),
      _pay('benpaid', member: 'ben', cents: 5000),
    ]);
    repo.waiting = {'kept', 'benkept'};
    final receivables = [_inv('a1'), _inv('b1', customer: 'ben')];
    final c = container();
    var money = await read(c);
    expect(money.creditOf('anna'), {'EUR': 3000}, reason: 'the balance counts it');
    expect(money.creditOf('ben'), {'EUR': 8000});
    expect(money.holdersAmong(receivables), {'ben'}, reason: 'anna has nothing to assign');
    expect(money.toMatch(receivables).map((r) => r.payment.id), ['benpaid']);
    TodoKind? todo(Receivable r) =>
        todoKindOf(r, ReminderMode.byHand, holdsUnassigned: money.holdersAmong(receivables));
    expect(todo(receivables.first), isNot(TodoKind.matchPayments));
    expect(todo(receivables.last), TodoKind.matchPayments);

    repo.waiting = {};
    c.invalidate(unassignedMoneyProvider);
    money = await read(c);
    expect(money.creditOf('anna'), {'EUR': 3000});
    expect(money.holdersAmong(receivables), {'anna', 'ben'});
    expect(money.toMatch(receivables).map((r) => r.payment.id).toSet(), {'kept', 'benkept', 'benpaid'});
    expect(todo(receivables.first), TodoKind.matchPayments);
  });

  test('one read of the workspace ledger for fifty customers, and a '
      'reminder or a hold read since changes nothing here', () async {
    for (var i = 0; i < 50; i++) {
      repo.ledger.add(_pay('p$i', member: 'c$i'));
    }
    final c = container();
    final money = await read(c);
    expect(money.paymentsOf, hasLength(50));
    expect(repo.workspaceReads, 1);
    expect(repo.memberReads, 0, reason: 'never one read per customer');

    c.invalidate(invoiceRemindersProvider);
    await c.read(invoiceRemindersProvider.future);
    await c.read(unassignedMoneyProvider.future);
    await Future<void>.delayed(Duration.zero);
    expect(repo.workspaceReads, 1, reason: 'a reminder reads nothing again');
  });

  test('a prepayment from before the invoice is in Payments to match, and '
      'the home counts exactly what the list shows', () {
    final money = UnassignedMoney(
      currency: 'EUR',
      paymentsOf: {
        'anna': [_left('prepaid')],
        'ben': [_left('credit', member: 'ben', cents: 3000)],
      },
    );
    // No confirmed payment event after the invoice: the old event-based
    // flag is false; the ledger still holds Anna's money.
    final receivables = [
      _inv('a1'),
      _inv('b1', customer: 'ben', open: 5000),
      _inv('c1', customer: 'cleo'),
    ];
    final rows = money.toMatch(receivables);
    final holders = money.holdersAmong(receivables);
    expect(rows.map((r) => r.payment.id), ['prepaid', 'credit']);
    expect({for (final r in rows) r.customerId}, holders);
    final matchCount = todoOf(
      receivables,
      mode: ReminderMode.byHand,
      holdsUnassigned: holders,
    ).firstWhere((t) => t.kind == TodoKind.matchPayments).tally.count;
    expect(matchCount, rows.length, reason: 'count = list length');
  });

  test('an invoice in another currency than the business never changes the '
      'payment\'s currency and is not offered', () {
    final money = UnassignedMoney(
      currency: 'EUR',
      paymentsOf: {
        'anna': [_left('p1')],
      },
    );
    final rows = money.toMatch([_inv('eur'), _inv('usd', currency: 'USD')]);
    expect(rows.single.candidates.map((c) => c.invoice.invoiceId), ['eur']);
    expect(
      money.holdersAmong([_inv('usd', currency: 'USD')]),
      isEmpty,
      reason: 'money in EUR is not held against a USD invoice',
    );
  });
}
