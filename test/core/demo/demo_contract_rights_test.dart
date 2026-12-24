// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers for the contracts of the business as the server does, whoever looks: a lease has its periods when its
// charge is added, and only whoever manages the purchases changes or ends a contract; the others read their own costs.
@Timeout(Duration(seconds: 45))
library;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_lease_seed.dart';
import 'package:deskilo/features/money/domain/business_contract.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/providers/money_queries_providers.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_visit.dart';

const _ws = demoFirstSpaceId;

/// The server's refusal of whoever lacks the right.
final _refused = throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkn01));

/// The telephone contract as the person of [container] reads it.
Future<ExpenseSchedule?> _phone(ProviderContainer container) async => [
  for (final s in await container.read(expenseRepositoryProvider).fetchExpenseSchedules(_ws))
    if (s.id == demoPhoneContractId) s,
].firstOrNull;

/// A cost of [memberId], of the contract [contractId] when it is one of the business.
ExpenseSchedule _cost(String id, String memberId, {String? contractId}) => ExpenseSchedule(
  id: id,
  workspaceId: _ws,
  memberId: memberId,
  title: id,
  amountCents: 1000,
  startsOn: DateTime(2026),
  unit: ScheduleUnit.month,
  contractId: contractId,
);

/// The one period of the cost [s].
ExpenseOccurrence _period(ExpenseSchedule s) => ExpenseOccurrence(
  id: 'period of ${s.id}',
  scheduleId: s.id,
  workspaceId: _ws,
  memberId: s.memberId,
  dueOn: s.startsOn,
  amountCents: s.amountCents,
);

void main() {
  test('who manages the purchases reads the contracts of the business and their own costs, nothing else', () async {
    final money = DemoMoney();
    final costs = [
      _cost('phone', 'owner', contractId: 'phone'),
      _cost('rent', 'owner', contractId: 'a lease'),
      _cost('outlay', 'colleague'),
      _cost('mine', 'member-1'),
    ];
    money.expenseSchedules.addAll(costs);
    money.expenseOccurrences.addAll(costs.map(_period));
    Future<(List<String>, List<String>)> read(Set<String> rights) async {
      money.expenses.rights = () async => rights;
      return (
        [for (final s in await money.expenses.fetchExpenseSchedules(_ws)) s.id],
        [for (final o in await money.expenses.fetchExpenseOccurrences(_ws)) o.scheduleId],
      );
    }

    for (final (right, ids) in [
      ('managePurchases', ['phone', 'mine']),
      ('viewRoster', ['mine']),
      ('approveExpenses', ['phone', 'rent', 'outlay', 'mine']),
    ]) {
      final (schedules, periods) = await read({right});
      expect(schedules, ids, reason: right);
      expect(periods, ids, reason: right);
    }
  });

  test('a charge added to the lease from a past day has its periods at once', () async {
    final owner = await DemoVisit().lookAs(DemoPersona.owner);
    final leases = owner.read(premisesLeaseRepositoryProvider);
    final lease = (await leases.fetchLeases(_ws)).first;
    final from = DateTime(lease.startsOn.year, lease.startsOn.month + 1);
    final changed = await leases.addTerm(
      _ws,
      LeaseTermCommand(
        leaseId: lease.id,
        revision: lease.revision,
        kind: LeaseTermKind.other,
        label: 'Parking',
        amountCents: 9000,
        effectiveFrom: from,
        requestId: 'parking',
      ),
    );
    final term = changed.terms.last;
    final page = await owner.read(leaseCommitmentRepositoryProvider).fetchCommitments(_ws, lease.id);
    final written = [for (final o in page.occurrences) if (o.termId == term.id) o];
    expect(written, isNotEmpty);
    expect(written.last.dueOn, from);
    expect(term.occurrencesDone, written.length);
  });

  test('the owner changes and ends the telephone contract', () async {
    final owner = await DemoVisit().lookAs(DemoPersona.owner);
    final expenses = owner.read(expenseRepositoryProvider);
    final phone = (await _phone(owner))!;
    final changed = await expenses.changeBusinessContract(
      _ws,
      scheduleId: phone.id,
      amountCents: 5290,
      effectiveFrom: phone.nextDue!,
      requestId: 'change',
    );
    expect(changed.effectiveFrom, phone.nextDue);
    final ended = await expenses.endBusinessContract(
      _ws,
      scheduleId: changed.id,
      endsOn: phone.nextDue!,
      reason: '',
      requestId: 'end',
    );
    expect(ended.contractId, phone.id);
  });

  test('a member reads their own costs, and neither changes, ends nor saves a contract', () async {
    final visit = DemoVisit();
    final phone = (await _phone(await visit.lookAs(DemoPersona.owner)))!;

    final member = await visit.lookAs(DemoPersona.member);
    final me = (await member.read(myMemberProvider.future))!.id;
    final expenses = member.read(expenseRepositoryProvider);
    expect([for (final s in await expenses.fetchExpenseSchedules(_ws)) s.memberId], everyElement(me));
    expect([for (final o in await expenses.fetchExpenseOccurrences(_ws)) o.memberId], everyElement(me));
    await expectLater(
      expenses.changeBusinessContract(
        _ws,
        scheduleId: phone.id,
        amountCents: 5290,
        effectiveFrom: phone.nextDue!,
        requestId: 'change',
      ),
      _refused,
    );
    await expectLater(
      expenses.endBusinessContract(_ws, scheduleId: phone.id, endsOn: phone.nextDue!, reason: '', requestId: 'end'),
      _refused,
    );
    await expectLater(
      expenses.saveBusinessContract(
        _ws,
        BusinessContractDraft(supplierId: 's', title: 'Cleaning', amountCents: 100, startsOn: phone.startsOn, unit: ScheduleUnit.month),
        requestId: 'save',
      ),
      _refused,
    );

    final after = (await _phone(await visit.lookAs(DemoPersona.owner)))!;
    expect((after.amountCents, after.status, after.endsOn), (phone.amountCents, phone.status, phone.endsOn));
  });
}
