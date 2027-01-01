// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers a request sent again under its id as the server does: with what the first one did, once; other content
// under the same id is refused, and another id is another request.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/money/demo_payment_apply.dart';
import 'package:deskilo/core/demo/data/profile_repository.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/expense_schedule_draft.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/domain/member_term_answer.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart' show FakeWorkspaceRepository;
import '../../helpers/screens/invoices.dart' show seededMoney;
import '../../helpers/test_clock.dart' show kTestNow;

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

  test('a new order, a new quote and a new invoice draft', () async {
    final orders = FakeCustomerOrderRepository(clock: () => kTestNow);
    Future<OrderSaved> order(String id, String note) =>
        orders.saveDraft('ws-1', input: OrderDraftInput(subjectId: 'c-1', lines: const [], notes: note, requestId: id));
    final first = await order('a', 'one');
    expect((await order('a', 'one')).orderId, first.orderId);
    await expectLater(order('a', 'two'), _refused(DkCode.dkg30));
    expect((await order('b', 'one')).orderId, isNot(first.orderId));
    expect((await orders.orders('ws-1')).orders, hasLength(2));

    final quotes = FakeCustomerQuoteRepository(clock: () => kTestNow);
    Future<QuoteSaved> quote(String id, String note) =>
        quotes.saveDraft('ws-1', input: QuoteDraftInput(subjectId: 'c-1', lines: const [], notes: note, requestId: id));
    final offered = await quote('a', 'one');
    expect((await quote('a', 'one')).quoteId, offered.quoteId);
    await expectLater(quote('a', 'two'), _refused(DkCode.dkg30));
    expect((await quote('b', 'one')).quoteId, isNot(offered.quoteId));

    final invoices = DemoMoney().standaloneInvoiceCommands;
    Future<StandaloneSaved> invoice(String id, String note) => invoices.saveDraft(
      workspaceId: 'ws-1',
      draft: StandaloneDraft(
        subjectMemberId: 'member-1',
        serviceDate: kTestNow,
        dueOn: kTestNow,
        lines: const [],
        buyerReference: note,
        requestId: id,
      ),
    );
    final drafted = await invoice('a', 'one');
    expect((await invoice('a', 'one')).draftId, drafted.draftId);
    await expectLater(invoice('a', 'two'), _refused(DkCode.dkg30));
    expect((await invoice('b', 'one')).draftId, isNot(drafted.draftId));
  });

  test('a member without an account, a role change and a share', () async {
    final space = FakeWorkspaceRepository.withWorkspace(featureFlags: {WorkspaceFeature.managedProfiles.name: true});
    Future<String> make(String id, String name) =>
        space.createManagedMember('ws-1', PersonalInfo(lastName: name), share: 50, requestId: id);
    final first = await make('a', 'Vogt');
    expect(await make('a', 'Vogt'), first);
    await expectLater(make('a', 'Lind'), _refused(DkCode.dkg30));
    expect(space.otherMembers.where((m) => m.id.startsWith('managed-')), hasLength(1));

    Future<MemberTermAnswer> share(String id, int pct) => space.requestMemberShare(first, pct, requestId: id);
    final changes = space.memberTermChanges.length;
    await share('b', 40);
    await share('b', 40);
    await expectLater(share('b', 30), _refused(DkCode.dkg30));
    expect(space.memberTermChanges, hasLength(changes + 1));

    Future<void> role(String id, {required bool admin}) =>
        space.requestRoleChange('ws-1', memberId: first, makeAdmin: admin, requestId: id);
    await role('c', admin: true);
    await role('d', admin: false);
    await role('c', admin: true);
    expect(space.lastRoleChange, ('ws-1', first, false), reason: 'sent again it asks for nothing more');
    await expectLater(role('c', admin: false), _refused(DkCode.dkg30));
  });

  test('a reminder, a usage record taken away and a privacy incident', () async {
    final money = await seededMoney(matched: false);
    final invoice = money.invoices.single.id;
    Future<void> remind(String id) => money.invoiceCommands.remindInvoice(invoice, requestId: id);
    await remind('a');
    await remind('a');
    expect(money.invoiceReminders[invoice], hasLength(1));
    await remind('b');
    expect(money.invoiceReminders[invoice], hasLength(2));

    Future<String> remove(String id, String record) =>
        money.accountCommands.requestUsageRecordDelete(record, requestId: id);
    final asked = await remove('a', 'u-1');
    expect(await remove('a', 'u-1'), asked);
    await expectLater(remove('a', 'u-2'), _refused(DkCode.dkg30));

    final profiles = FakeProfileRepository();
    Future<int> incident(String id, String note) => profiles.recordPrivacyIncident(
      workspaceId: 'ws-1',
      kind: 'data_breach',
      note: note,
      requestId: id,
    );
    expect(await incident('a', 'one'), await incident('a', 'one'));
    await expectLater(incident('a', 'two'), _refused(DkCode.dkg30));
    expect(profiles.privacyIncidents, hasLength(1));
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
