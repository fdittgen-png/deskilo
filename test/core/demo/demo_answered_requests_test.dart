// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers a request sent again under its id as the server does: with what the first one did, once; other content
// under the same id is refused, and another id is another request.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_apply.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/expense_schedule_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/screens/invoices.dart' show seededMoney;

Matcher _refused(String code) =>
    throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

void main() {
  test('more half days', () async {
    final events = FakeEventRepository();
    Future<String> ask(String id, int halfDays) => events.requestQuotaExtension(
      'ws-1',
      requestId: id,
      period: '2026-05',
      halfDays: halfDays,
    );
    final first = await ask('a', 4);
    expect(await ask('a', 4), first);
    await expectLater(ask('a', 5), _refused(DkCode.dkg30));
    expect(events.events, hasLength(1));
    expect(await ask('b', 4), isNot(first));
    expect(events.events, hasLength(2));
  });

  test('a recurring expense', () async {
    final money = DemoMoney();
    Future<String> set(String id, int cents) =>
        money.expenses.createExpenseSchedule(
          'ws-1',
          ExpenseScheduleDraft(
            title: 'Internet',
            amountCents: cents,
            startsOn: DateTime(2026, 5),
            unit: ScheduleUnit.month,
          ),
          requestId: id,
        );
    final first = await set('a', 3999);
    expect(await set('a', 3999), first);
    await expectLater(set('a', 4500), _refused(DkCode.dkg30));
    expect(money.expenseSchedules, hasLength(1));
    await set('b', 3999);
    expect(money.expenseSchedules, hasLength(2));
  });

  test('a payout', () async {
    final money = await seededMoney(matched: false);
    final note = money.invoices.single.copyWith(totalCents: -17760);
    money.invoices[0] = note;
    final commands = FakeInvoiceActionCommands(money);
    Future<void> pay(String id, int cents) => commands.settleCreditInvoice(
      note.id,
      requestId: id,
      amountCents: cents,
    );
    await pay('a', 3000);
    await pay('a', 3000);
    await expectLater(pay('a', 4000), _refused(DkCode.dkg30));
    expect(demoRefundDue(money, note), 14760);
    await pay('b', 3000);
    expect(demoRefundDue(money, note), 11760);
  });

  test(
    'an occurrence that was answered is not answered a second time',
    () async {
      final money = DemoMoney()
        ..expenseOccurrences.add(
          ExpenseOccurrence(
            id: 'occ-1',
            scheduleId: 'schedule-1',
            workspaceId: 'ws-1',
            memberId: 'member-1',
            dueOn: DateTime.utc(2026, 8),
            amountCents: 3999,
            scheduleTitle: 'Internet',
            scheduledAmountCents: 3999,
          ),
        );
      Future<void> confirm() => money.expenses.confirmExpenseOccurrence(
        occurrenceId: 'occ-1',
        amountCents: 3999,
      );
      await confirm();
      await expectLater(confirm(), _refused(DkCode.dkd01));
      expect(money.confirmedOccurrences, hasLength(1));
    },
  );
}
