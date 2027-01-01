// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers one amount due for an invoice and one amount to pay back for a credit note, as the server does
// (`invoice_still_due_cents`, `credit_note_refund_due_cents`; pgTAP 960 holds the same figures).
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/fake_business_receivables.dart';
import 'package:deskilo/core/demo/data/money/demo_credit_note_refund.dart';
import 'package:deskilo/core/demo/data/money/demo_customer_statement.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_apply.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/ids/request_id.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/business_receivables.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/invoices.dart' show seededMoney;

/// A space that has [money] and nothing else the statement reads.
class _Space extends Fake implements DemoSpaceParts {
  _Space(this.money);

  @override
  final DemoMoney money;

  @override
  final FakeWorkspaceRepository workspaces = FakeWorkspaceRepository();
}

/// The documents of one customer, by a short name.
class _Books {
  _Books(this.money, this._first);

  final DemoMoney money;
  final Invoice _first;

  static Future<_Books> open() async {
    final money = await seededMoney(matched: false);
    final first = money.invoices.single;
    money.invoices.clear();
    return _Books(money, first);
  }

  /// Issues [id] of [cents]; a credit note is negative and names what it credits.
  void issue(String id, int cents, {String? credits, int day = 0}) =>
      money.invoices.add(
        _first.copyWith(
          id: id,
          number: id,
          totalCents: cents,
          creditOfInvoiceId: credits,
          issuedAt: _first.issuedAt.add(Duration(days: day - 20)),
        ),
      );

  Invoice of(String id) => money.invoices.singleWhere((i) => i.id == id);
  int due(String id) => demoStillDue(money, of(id));
  int back(String id) => demoRefundDue(money, of(id));

  /// Matches a new payment of [cents] to [id] and answers how it was recorded.
  Future<String> pay(
    String id,
    int cents, [
    MatchResolution resolution = MatchResolution.exact,
  ]) async {
    await money.invoiceCommands.matchInvoice(
      invoiceId: id,
      paymentLedgerId: money.seedPayment(_first.memberId, cents),
      resolution: resolution,
      note: 'note',
    );
    return money.invoiceMatchesStore[id]!.resolution;
  }

  Future<void> payOut(String id) =>
      FakeInvoiceActionCommands(money).settleCreditInvoice(id, requestId: newRequestId());

  /// The customer's statement: each document with what is left of it, "credited" where credit notes cover it, and the
  /// balance; then the balance of the account, which counts what is owed to the customer.
  Future<String> statement() async {
    final read = await demoCustomerStatementReader(_Space(money))
        .read('ws-1', _first.memberId, _first.issuedAt.add(const Duration(days: 365)));
    final account = await money.accountQueries.fetchMemberAccount(_first.memberId);
    return [
      for (final c in read.currencies)
        for (final l in c.lines) '${l.number} ${l.stillDueCents} ${l.state.name}${l.credited ? ' credited' : ''}',
      '${read.currencies.fold(0, (sum, c) => sum + c.balanceCents)} / ${account.netPositionCents}',
    ].join(', ');
  }

  /// What the receivables list: each document with its amount.
  Future<Map<String, int>> listed() async {
    final page = await FakeBusinessReceivablesRepository((_) => money)
        .page('ws-1', _first.currency);
    return {
      for (final ReceivableInvoiceRow r in page.rows) r.number: r.stillDueCents,
    };
  }
}

final _nothingToPayBack = throwsA(
  isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dki11),
);

void main() {
  /// 3,736.80 with 2,000.00 paid and a credit note of 177.60.
  Future<_Books> orderWithAdvance() async {
    final books = await _Books.open();
    books.issue('A', 373680);
    await books.pay('A', 200000, MatchResolution.underAccepted);
    books.issue('CN', -17760, credits: 'A', day: 1);
    return books;
  }

  test('a credit note lowers what is due: 1,559.20 is due, nothing is paid back, and it settles the invoice', () async {
    final books = await orderWithAdvance();
    expect((books.due('A'), books.back('CN')), (155920, 0));
    expect(await books.listed(), {'A': 155920});
    await expectLater(books.payOut('CN'), _nothingToPayBack);
    await expectLater(
      books.pay('A', 173680),
      throwsStateError,
      reason: 'the amount without the credit note',
    );
    expect(await books.pay('A', 155920), 'exact');
    expect((books.due('A'), books.back('CN')), (0, 0));
    expect(await books.listed(), isEmpty);
  });

  test('a page that leaves the credit note out calls the right amount a part: it settles the invoice', () async {
    final books = await orderWithAdvance();
    expect(
      await books.pay('A', 155920, MatchResolution.underAccepted),
      'exact',
    );
    books.issue('B', 5000);
    await expectLater(
      books.pay('B', 5000, MatchResolution.underAccepted),
      throwsStateError,
      reason: 'without a credit note the whole amount is no part',
    );
  });

  test('a first payment is measured against what is due, and an invoice credited in full takes none', () async {
    final books = await _Books.open();
    books
      ..issue('A', 10000)
      ..issue('CN', -3000, credits: 'A', day: 1);
    expect((books.due('A'), books.back('CN')), (7000, 0));
    expect(await books.pay('A', 7000), 'exact');
    books
      ..issue('B', 5000)
      ..issue('CB', -5000, credits: 'B', day: 1);
    expect((books.due('B'), books.back('CB')), (0, 0));
    await expectLater(books.pay('B', 100), throwsStateError);
  });

  test(
    'a payout pays back what the invoice has beyond its total, once',
    () async {
      final books = await _Books.open();
      books.issue('A', 10000);
      await books.pay('A', 9000, MatchResolution.underAccepted);
      books.issue('CN', -3000, credits: 'A', day: 1);
      expect((books.due('A'), books.back('CN')), (0, 2000));
      expect(await books.listed(), {'CN': 2000});
      await books.payOut('CN');
      expect(books.money.ledger.last.amountCents, 2000);
      expect(books.money.invoiceMatchesStore['CN']!.paidCents, 2000);
      expect((books.due('A'), books.back('CN')), (0, 0));
      expect(await books.listed(), isEmpty);
    },
  );

  test('of two credit notes the newest is paid back first', () async {
    final books = await _Books.open();
    books.issue('A', 10000);
    await books.pay('A', 9000, MatchResolution.underAccepted);
    books
      ..issue('C1', -2000, credits: 'A', day: 1)
      ..issue('C2', -2500, credits: 'A', day: 2);
    expect((books.back('C1'), books.back('C2')), (1000, 2500));
    await books.payOut('C1');
    expect((books.back('C1'), books.back('C2')), (0, 2500));
    await books.payOut('C2');
    expect((books.due('A'), books.back('C1'), books.back('C2')), (0, 0, 0));
  });

  test('a cancelled credit note counts for nothing; one that names no invoice is paid back whole', () async {
    final books = await _Books.open();
    books
      ..issue('A', 10000)
      ..issue('CN', -3000, credits: 'A', day: 1)
      ..issue('own', -1500);
    books.money.invoices[1] = books.of('CN').copyWith(voidedAt: DateTime(2026));
    expect(
      (books.due('A'), books.back('CN'), books.back('own')),
      (10000, 0, 1500),
    );
  });

  test('an excess kept as a credit is not paid back too', () async {
    final books = await _Books.open();
    books
      ..issue('A', 10000)
      ..issue('CN', -3000, credits: 'A', day: 1);
    expect(
      await books.pay('A', 9000, MatchResolution.overCreditNote),
      'over_credit_note',
    );
    expect((books.due('A'), books.back('CN')), (0, 0));
  });

  test('settled at the lowered amount, the balance is nothing: the invoice keeps what its credit note covers', () async {
    final books = await _Books.open();
    books
      ..issue('A', 373680)
      ..issue('CN', -17760, credits: 'A', day: 1);
    expect(await books.statement(), 'A 373680 open, CN -17760 creditNote, 355920 / -355920');
    expect(await books.pay('A', 355920), 'exact');
    expect(await books.statement(), 'A 17760 partlyPaid credited, CN -17760 creditNote, 0 / 0');
  });

  test('an excess kept as a credit is the customer\'s once; an invoice without a credit note leaves the statement', () async {
    final books = await _Books.open();
    books
      ..issue('A', 10000)
      ..issue('CN', -3000, credits: 'A', day: 1);
    await books.pay('A', 9000, MatchResolution.overCreditNote);
    expect(await books.statement(), 'A 3000 partlyPaid credited, CN -3000 creditNote, -2000 / 2000');
    final plain = await _Books.open();
    plain.issue('B', 10000);
    await plain.pay('B', 10000);
    expect(await plain.statement(), '0 / 0');
  });

  test('a credit note paid back in part keeps the rest, which closed the invoice', () async {
    final books = await _Books.open();
    books.issue('A', 10000);
    await books.pay('A', 9000, MatchResolution.underAccepted);
    books.issue('CN', -3000, credits: 'A', day: 1);
    expect(await books.statement(), 'A 1000 partlyPaid credited, CN -3000 creditNote, -2000 / 2000');
    await books.payOut('CN');
    expect(await books.statement(), 'A 1000 partlyPaid credited, CN -1000 creditNote, 0 / 0');
  });

  test('a credit note cancelled after the lowered amount was paid leaves the rest to be collected', () async {
    final books = await _Books.open();
    books
      ..issue('A', 10000)
      ..issue('CN', -3000, credits: 'A', day: 1);
    await books.pay('A', 7000);
    books.money.invoices[1] = books.of('CN').copyWith(voidedAt: DateTime(2026));
    expect(books.due('A'), 3000);
    expect(await books.pay('A', 3000), 'exact');
    expect((books.due('A'), await books.statement()), (0, '0 / 0'));
    await expectLater(
      books.pay('A', 100),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dki06)),
      reason: 'settled, it takes no more',
    );
  });

  test('a credit note paid back in part stays listed with the rest, and a payout that waits is named beside it', () async {
    final books = await _Books.open();
    books.issue('a', 10000);
    await books.pay('a', 10000);
    books.issue('n', -9000, credits: 'a', day: 1);
    demoRefundPay(books.money, books.of('n'), amountCents: 4000);
    final receivables = FakeBusinessReceivablesRepository((_) => books.money);
    var row = (await receivables.page('ws-1', books.of('n').currency)).rows.single;
    expect((row.state, row.stillDueCents, row.refundWaitingCents), (ReceivableState.refundDue, 5000, 0));
    // the whole payout waits for its approval: nothing can be paid back a second time, and the note is not gone
    books.money.invoiceMatchesStore['n'] = books.money.invoiceMatchesStore['n']!.copyWith(paidCents: -9000, status: 'pending');
    row = (await receivables.page('ws-1', books.of('n').currency)).rows.single;
    expect((row.stillDueCents, row.refundWaitingCents), (0, 9000));
    final sum = (await receivables.summary('ws-1')).rows.single;
    expect((sum.refundDueCents, sum.refundWaitingCents, sum.receivableCents), (0, 9000, 0));
  });

  test('what was given up is asked for nowhere', () async {
    final books = await _Books.open();
    books.issue('a', 10000);
    await books.pay('a', 4000, MatchResolution.underAccepted);
    books.money.invoiceMatchesStore['a'] = books.money.invoiceMatchesStore['a']!.copyWith(writeoffAt: DateTime(2026, 9, 9));
    final receivables = FakeBusinessReceivablesRepository((_) => books.money);
    expect(demoInvoiceBalance(books.money, books.of('a')).givenUp, 6000);
    expect(books.due('a'), 0);
    expect((await receivables.summary('ws-1')).rows, isEmpty);
    expect((await receivables.page('ws-1', books.of('a').currency)).rows, isEmpty);
  });

  test('an invoice whose rest waits for approval stays in the list, with what waits', () async {
    final books = await _Books.open();
    books.issue('a', 10000);
    await books.pay('a', 4000, MatchResolution.underAccepted);
    final first = books.money.invoiceMatchesStore['a']!;
    final receivables = FakeBusinessReceivablesRepository((_) => books.money);
    // what the list and its sum say while [cents] more wait
    Future<(ReceivableState?, int, int, int)> waiting(int cents) async {
      books.money.invoiceMatchPaymentsStore['a'] = [first, first.copyWith(paidCents: cents, status: 'pending')];
      final row = (await receivables.page('ws-1', books.of('a').currency)).rows.single;
      final sum = (await receivables.summary('ws-1')).rows.single;
      expect((sum.toCollectCents, sum.awaitingCents), (row.stillDueCents, row.awaitingCents));
      return (row.state, row.stillDueCents, row.awaitingCents, sum.receivableCents);
    }

    expect(await waiting(2000), (ReceivableState.toCollect, 4000, 2000, 6000));
    expect(await waiting(6000), (ReceivableState.awaiting, 0, 6000, 6000));
  });

  test('while a further payment waits no reminder goes out and the rest cannot be given up', () async {
    final books = await _Books.open();
    final events = FakeEventRepository();
    final part = WorkspaceEvent(
      id: 'part',
      workspaceId: 'ws-1',
      type: EventType.invoicePayment,
      action: EventAction.created,
      actorMemberId: 'owner',
      subjectMemberId: 'c',
      payload: const {'invoice_id': 'a', 'paid_cents': 2000, 'additional': true},
      status: EventStatus.pending,
      createdAt: DateTime(2026, 9, 9),
    );
    books.issue('a', 10000);
    await books.pay('a', 4000, MatchResolution.underAccepted);
    final first = books.money.invoiceMatchesStore['a']!;
    books.money.invoiceMatchPaymentsStore['a'] = [first, first.copyWith(paidCents: 2000, status: 'pending')];
    events.events.add(part);
    final balance = demoInvoiceBalance(books.money, books.of('a'));
    expect((balance.paid, balance.waiting, balance.toCollect), (4000, 2000, 4000));
    await expectLater(books.money.invoiceCommands.remindInvoice('a', requestId: 'remind-1'), throwsStateError);
    await expectLater(
      events.requestInvoiceWriteoff('a'),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dki17)),
    );
    // refused: it is asked for again, and the rest may be given up
    books.money.invoiceMatchPaymentsStore['a'] = [first];
    events.events
      ..clear()
      ..add(part.copyWith(status: EventStatus.rejected));
    await books.money.invoiceCommands.remindInvoice('a', requestId: 'remind-2');
    expect(await events.requestInvoiceWriteoff('a'), isNotEmpty);
  });
}
