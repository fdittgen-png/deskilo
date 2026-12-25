// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The prices of one contract read together: its state, its next day and the period a new price counts from.
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/recurring_cost.dart';
import 'package:flutter_test/flutter_test.dart';

/// One price of the contract [contract].
ExpenseSchedule _price(
  String id, {
  String? contract,
  int cents = 2499,
  DateTime? from,
  DateTime? until,
  DateTime? next,
  DateTime? anchor,
  int? times,
  ScheduleStatus status = ScheduleStatus.active,
}) => ExpenseSchedule(
  id: id,
  workspaceId: 'ws',
  memberId: 'm',
  title: id,
  amountCents: cents,
  startsOn: from ?? DateTime(2026, 6, 22),
  unit: ScheduleUnit.month,
  endsOn: until,
  nextDue: next,
  anchorOn: anchor,
  repeatCount: times,
  status: status,
  contractId: contract ?? id,
);

void main() {
  test('a contract with two prices is one entry, at the price of its next period', () {
    final costs = recurringCosts([
      _price('b', contract: 'a', cents: 2999, from: DateTime(2027, 1, 22), anchor: DateTime(2026, 6, 22), next: DateTime(2027, 1, 22)),
      _price('a', until: DateTime(2027, 1, 21), next: DateTime(2026, 12, 22)),
    ]);
    expect(costs, hasLength(1));
    expect(costs.single.next.amountCents, 2499);
    expect(costs.single.nextDue, DateTime(2026, 12, 22));
    expect(costs.single.state, RecurringCostState.running);
    expect(costs.single.latest.id, 'b');
    expect(costs.single.since, DateTime(2026, 6, 22));
  });

  test('a price whose periods all moved to the next one is not listed', () {
    final day = DateTime(2026, 6, 22);
    final cost = recurringCosts([
      _price('a', until: day, status: ScheduleStatus.ended),
      _price('b', contract: 'a', cents: 2999, from: day, anchor: day, next: day),
    ]).single;
    expect([for (final p in cost.prices) p.id], ['b']);
    expect(cost.id, 'a');
  });

  test('the states: running, ending on a day, ending after a count, ended', () {
    expect(RecurringCost([_price('a', next: DateTime(2026, 12, 22))]).state, RecurringCostState.running);
    expect(RecurringCost([_price('a', until: DateTime(2027))]).state, RecurringCostState.ending);
    final counted = RecurringCost([_price('a', times: 3)]);
    expect(counted.until, DateTime(2026, 8, 22));
    expect(counted.state, RecurringCostState.ending);
    final ended = RecurringCost([_price('a', until: DateTime(2026, 7), next: DateTime(2026, 7, 22), status: ScheduleStatus.ended)]);
    expect(ended.state, RecurringCostState.ended);
    expect(ended.nextDue, isNull);
  });

  test('running ones by next day, ended ones last; rents and own expenses are not listed', () {
    final all = [
      _price('ended', until: DateTime(2026, 7), status: ScheduleStatus.ended),
      _price('late', next: DateTime(2027, 2)),
      _price('soon', next: DateTime(2027)),
      _price('rent', contract: 'lease'),
    ];
    expect([for (final c in recurringCosts(all)) c.id], ['soon', 'late', 'ended']);
    expect(hasRentElsewhere(all), isTrue);
    expect(hasRentElsewhere(all.take(3)), isFalse);
  });

  test('a new price counts from the first period on or after its day', () {
    final cost = RecurringCost([_price('a', from: DateTime(2026, 1, 31), until: DateTime(2026, 6, 30))]);
    expect(cost.firstPeriodFrom(DateTime(2026, 2, 10)), DateTime(2026, 2, 28));
    expect(cost.firstPeriodFrom(DateTime(2026, 3)), DateTime(2026, 3, 31));
    expect(cost.firstPeriodFrom(DateTime(2025)), DateTime(2026, 1, 31));
    expect(cost.firstPeriodFrom(DateTime(2026, 7)), isNull);
  });
}
