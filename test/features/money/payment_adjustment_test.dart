// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What refunds, disputes and fees leave of an online payment.
import 'package:deskilo/features/money/domain/payment_adjustment.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// One record of the provider; [holds] as the server says it.
PaymentAdjustment record(int? cents, {AdjustmentKind kind = AdjustmentKind.refund, String currency = 'EUR', bool holds = true}) => PaymentAdjustment(
  id: '$kind$cents$currency',
  kind: kind,
  state: holds ? AdjustmentState.done : AdjustmentState.failed,
  reportedAt: DateTime.utc(2027, 1, 3),
  amountCents: cents,
  currency: cents == null ? '' : currency,
  holds: holds,
);

/// What [records] leave of 100.00 euros.
PaymentRemainder of100(List<PaymentAdjustment> records) => PaymentRemainder.of(paidCents: 10000, currency: 'EUR', records: records);

void main() {
  test('20 and 30 of 100: 50 left', () {
    final left = of100([record(2000), record(3000)]);
    expect((left.goneCents, left.leftCents, left.gone.length), (5000, 5000, 2));
  });

  test('an amount not reported shows no sum and nothing left', () {
    final left = of100([record(2000), record(null)]);
    expect((left.unreported, left.goneCents, left.leftCents), (true, null, null));
  });

  test('a refund that failed, a dispute that was won and a fee lessen nothing', () {
    final left = of100([
      record(2000, holds: false),
      record(null, holds: false),
      record(4000, kind: AdjustmentKind.dispute, holds: false),
      record(1500, kind: AdjustmentKind.fee),
    ]);
    expect((left.goneCents, left.leftCents, left.gone.length), (0, 10000, 0));
  });

  test('a record in another currency is in no sum, and what is left is not claimed beside it', () {
    final left = of100([record(2000), record(3000, currency: 'USD')]);
    expect((left.goneCents, left.leftCents, left.others.single.amountCents), (2000, null, 3000));
  });

  test('a refund and a dispute about the same money are never a negative rest', () {
    final left = of100([record(6000), record(10000, kind: AdjustmentKind.dispute)]);
    expect((left.goneCents, left.leftCents, left.overPaid(10000)), (16000, null, true));
    expect(of100([record(10000)]).overPaid(10000), isFalse);
  });

  test('the answer of the server is read; a word this app does not know stays unknown', () {
    final r = PaymentAdjustment.fromJson(JsonReader.of(const {
      'id': 'a', 'kind': 'dispute', 'state': 'paused', 'amount_cents': null, 'currency': null, 'day': null,
      'reported_at': '2027-01-03T10:00:00Z', 'holds': true, 'waits': true,
      'answers': [{'what': 'credit_note', 'owes': 'undecided', 'said_at': '2027-01-04T10:00:00Z', 'credit_note_number': 'A-2'}],
    }, context: 'payment_adjustments_v1.records'));
    expect((r.kind, r.state, r.stateWire, r.amountCents, r.waits), (AdjustmentKind.dispute, AdjustmentState.unknown, 'paused', null, true));
    expect((r.answers.single.what, r.answers.single.owes, r.answers.single.creditNoteNumber), (AdjustmentWhat.creditNote, OwesAgain.undecided, 'A-2'));
  });
}
