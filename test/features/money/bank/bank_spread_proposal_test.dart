// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is proposed for a movement that holds the money of several customers, as the payout of a card terminal does:
// the invoices of its day or the day before that add up exactly, and nothing where a person has to decide.
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_split_plan.dart';
import 'package:deskilo/features/money/domain/bank/bank_split_proposal.dart';
import 'package:flutter_test/flutter_test.dart';

/// Money in of 245.00 on 21 October as the server sends it, with [more].
StoredBankLine _line([Map<String, Object?> more = const {}]) => StoredBankLine.fromJson({
  'id': 'l1',
  'position': 1,
  'booking_date': '2026-10-21',
  'value_date': '2026-10-21',
  'amount_cents': 24500,
  'currency': 'EUR',
  'status': 'open',
  'counterparty_name': 'Card terminal',
  'remittance': 'Payout 4711',
  ...more,
})!;

/// An open invoice of [cents] of its own customer, issued on [day] of October.
OpenInvoice _open(String number, int cents, {int day = 21, String currency = 'EUR', String? member, String? name}) => OpenInvoice(
  id: 'id-$number',
  number: number,
  memberId: member ?? 'm-$number',
  memberName: name ?? 'Customer $number',
  currency: currency,
  issuedAt: DateTime.utc(2026, 10, day),
  dueCents: cents,
);

/// The numbers of the invoices proposed for [line].
List<String> _proposed(StoredBankLine line, List<OpenInvoice> open) =>
    [for (final p in BankSplitProposal.of(line, open).plan.parts) p.number];

void main() {
  final three = [_open('A-1', 16000), _open('B-1', 7500, day: 20), _open('C-1', 1000)];

  test('three invoices of three customers that add up exactly are proposed, each whole', () {
    final plan = BankSplitProposal.of(_line(), [...three, _open('D-1', 3300)]).plan;
    expect({for (final p in plan.parts) p.customerName: p.appliedCents}, {
      'Customer A-1': 16000,
      'Customer B-1': 7500,
      'Customer C-1': 1000,
    });
    expect((plan.unallocatedCents, plan.isReady), (0, true));
    expect(plan.parts.every((p) => p.stillDueCents == 0), isTrue);
  });

  test('an invoice of an earlier or a later day, or in another currency, is not looked at', () {
    for (final other in [_open('C-1', 1000, day: 19), _open('C-1', 1000, day: 22), _open('C-1', 1000, currency: 'CHF')]) {
      expect(_proposed(_line(), [three[0], three[1], other]), isEmpty);
    }
  });

  test('two ways to add up, or one invoice of the whole amount, leave the choice to the person', () {
    expect(_proposed(_line(), [...three, _open('D-1', 8500)]), isEmpty, reason: '160 + 85 fits as well');
    expect(_proposed(_line(), [...three, _open('D-1', 24500)]), isEmpty, reason: 'one invoice fits alone');
  });

  test('an invoice the bank names goes first, and nothing stands beside a sure match', () {
    final named = _line({'remittance': 'D-1'});
    final whole = _open('D-1', 24500);
    expect(_proposed(named, [...three, whole]), ['D-1']);
    expect(_proposed(named, [...three, _open('D-1', 30000)]), isEmpty, reason: 'the bank names whose money it is');
    expect(_proposed(_line({'counterparty_name': 'Berta Ltd'}), [...three, _open('D-1', 99, name: 'Berta')]), isEmpty,
        reason: 'a customer of the business paid');
    expect(
      _proposed(_line({'declared_candidates': [
        {'id': 'p1', 'amount_cents': 24500, 'member_id': 'm1', 'payer': 'Ada'},
      ]}), three),
      isEmpty,
      reason: 'a customer said they paid this amount',
    );
  });

  test('what is still free on a movement given in part is proposed the same way', () {
    final part = _line({
      'status': 'recorded',
      'allocations': [
        {'invoice_id': 'id-A-1', 'number': 'A-1', 'amount_cents': 16000, 'member_id': 'm-A-1'},
      ],
      'credit_left_cents': 0,
      'left_on_line_cents': 8500,
    });
    expect(BankSplitPlan.of(part).freeCents, 8500);
    expect(_proposed(part, [three[1], three[2]]), ['B-1', 'C-1']);
  });

  test('a movement recorded whole for one customer is not spread', () {
    final whole = _line({'status': 'recorded', 'credit_left_cents': 24500, 'payment_member_id': 'm-Z'});
    expect(_proposed(whole, three), isEmpty);
  });

  test('five hundred open invoices on one day are answered at once, with no proposal', () {
    final watch = Stopwatch()..start();
    expect(_proposed(_line(), [...three, for (var i = 0; i < 500; i++) _open('X-$i', 1003 + 7 * i)]), isEmpty);
    expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test('five hundred invoices above the amount do not hide the three that add up', () {
    expect(_proposed(_line(), [...three, for (var i = 0; i < 500; i++) _open('X-$i', 24501 + i)]), ['B-1', 'A-1', 'C-1']);
  });

  test('more invoices than one person can check in a proposal are left to them', () {
    expect(_proposed(_line({'amount_cents': 900}), [for (var i = 0; i < 9; i++) _open('Y-$i', 100)]), isEmpty);
  });
}
