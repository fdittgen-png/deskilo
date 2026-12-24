// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo runs a contract of the business as the server does: 24.99 a month from 22 June, read on 21 December, is six
// periods, 149.94, the next on 22 December. The cases are those of supabase/tests/database/1364_recurring_cost_dates.sql.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_contract_periods.dart';
import 'package:deskilo/features/money/domain/business_contract.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/lease_commitment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// A monthly contract of the business from [from] at [cents], nothing of it written yet.
ExpenseSchedule _contract(DateTime from, int cents, {String id = 'c'}) => ExpenseSchedule(
  id: id,
  workspaceId: 'ws',
  memberId: 'm',
  title: 'Internet',
  amountCents: cents,
  startsOn: from,
  unit: ScheduleUnit.month,
  status: ScheduleStatus.active,
  nextDue: from,
  supplierId: 's',
  contractId: id,
);

/// The refusal of a contract's [field].
Matcher _refuses(String field) => throwsA(
  isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkx13).having((e) => e.details, 'details', field),
);

void main() {
  late List<ExpenseSchedule> schedules;
  late FakeLeaseCommitmentRepository periods;

  /// The contracts on [day].
  DemoContractPeriods on(DateTime day) =>
      DemoContractPeriods(schedules: schedules, periods: periods, now: day, actorId: 'boss');

  /// The periods of the contract, oldest first, as month-day=cents.
  List<String> listed() => [
    for (final o in (periods.occurrencesByLease['c'] ?? const <CommitmentOccurrence>[]).reversed)
      '${o.dueOn.month}-${o.dueOn.day}=${o.expectedCents}',
  ];

  setUp(() {
    schedules = [_contract(DateTime(2026, 6, 22), 2499)];
    periods = FakeLeaseCommitmentRepository();
  });

  test('six periods are due, the next is 22 December, and a second run adds none', () {
    on(DateTime(2026, 12, 21))
      ..run('c')
      ..run('c');
    final written = periods.occurrencesByLease['c']!;
    expect(written, hasLength(6));
    expect(written.fold(0, (sum, o) => sum + o.expectedCents), 14994);
    expect(schedules.single.nextDue, DateTime(2026, 12, 22));
  });

  test('a new price keeps the six and moves the seventh', () {
    on(DateTime(2026, 12, 21)).run('c');
    final changed = on(DateTime(2026, 12, 21)).change('ws', 'c', 2999, DateTime(2026, 12));
    expect(changed.effectiveFrom, DateTime(2026, 12, 22));
    on(DateTime(2026, 12, 22)).run(changed.id);
    expect(listed(), ['6-22=2499', '7-22=2499', '8-22=2499', '9-22=2499', '10-22=2499', '11-22=2499', '12-22=2999']);
    expect(schedules.first.status, ScheduleStatus.ended);
    expect(schedules.last.isBusinessContract, isTrue);
    expect(schedules.last.contractId, 'c');
  });

  test('a new price inside a series of the 31st falls on the 31st again', () {
    schedules = [_contract(DateTime(2026, 1, 31), 1000)];
    on(DateTime(2026, 4, 30))
      ..run('c')
      ..change('ws', 'c', 1200, DateTime(2026, 2, 28));
    expect(listed(), ['1-31=1000', '2-28=1200', '3-31=1200', '4-30=1200']);
  });

  test('a matched later period refuses the change, and an end keeps it', () async {
    final day = on(DateTime(2026, 11, 30))..run('c');
    final october = periods.occurrencesByLease['c']!.firstWhere((o) => o.dueOn.month == 10);
    await periods.matchCommitments(
      'ws',
      CommitmentMatchCommand(
        purchaseId: 'bill',
        revision: 1,
        allocations: [CommitmentAllocation(occurrenceId: october.id, lineNo: 1, cents: 2499)],
        requestId: 'r',
      ),
    );
    expect(() => day.change('ws', 'c', 2999, DateTime(2026, 9)), _refuses('effective_from'));
    final ended = day.end('ws', 'c', DateTime(2026, 8, 31), ' moved ');
    expect(ended.removed, 2);
    expect(listed(), ['6-22=2499', '7-22=2499', '8-22=2499', '10-22=2499']);
    expect(schedules.single.status, ScheduleStatus.ended);
    expect((schedules.single.endReason, schedules.single.endedByMemberId), ('moved', 'boss'));
  });

  test('a contract of another business is unknown, a price it has or of zero is refused', () {
    final day = on(DateTime(2026, 7));
    expect(() => day.change('other', 'c', 2999, DateTime(2026, 8)), _refuses('schedule'));
    expect(() => day.end('other', 'c', DateTime(2026, 8), ''), _refuses('schedule'));
    expect(() => day.change('ws', 'c', 2499, DateTime(2026, 8)), _refuses('amount'));
    expect(() => day.change('ws', 'c', 0, DateTime(2026, 8)), _refuses('amount'));
  });

  test('an answer without its facts is a failed read, never an empty one', () {
    expect(() => BusinessContractChanged.fromJson(null), throwsA(anything));
    expect(() => BusinessContractChanged.fromJson({'id': 'x'}), throwsA(anything));
    expect(() => BusinessContractEnded.fromJson({'id': 'x', 'contract_id': 'x', 'ends_on': '2026-08-31'}), throwsA(anything));
  });
}
