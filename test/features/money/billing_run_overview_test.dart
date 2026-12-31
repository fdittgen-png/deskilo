// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the runs could not issue: read from the server's answer, counted beside the month, listed with the reason in words
// and one button, and gone once the invoice is there.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/presentation/invoicing/not_issued_list.dart';
import 'package:deskilo/features/money/providers/billing_run_overview_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// One row as the server sends it.
Map<String, dynamic> _json(String kind, String code, {List<String> detail = const [], String? member = 'm1'}) => {
  'member_id': member,
  'name': member == null ? '' : 'Ada',
  'kind': kind,
  'subject_id': 's-$kind-$code',
  'period': '2026-11',
  'code': code,
  'detail': detail,
  'first_at': '2026-10-29T02:00:00Z',
  'last_at': '2026-10-30T02:00:00Z',
};

/// Shows the list alone over [read].
Future<void> _show(WidgetTester tester, FutureOr<BillingRunOverview> Function(Ref) read) => tester.pumpWidget(ProviderScope(
  overrides: [
    billingRunOverviewProvider.overrideWith(read),
    invoicingOverviewProvider.overrideWith((ref) => Completer<InvoicingOverview>().future),
    mayChangeLegalIdentityProvider.overrideWithValue(true),
  ],
  child: const MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: NotIssuedList(),
  ),
));

void main() {
  test('the answer is read whole; a word a newer server sends keeps its row', () {
    final read = BillingRunOverview.fromJson({
      'last_run': {'looked_through': '2026-10-30', 'ran_at': '2026-10-30T02:00:00Z', 'issued': 2, 'not_issued': 1},
      'not_issued': [_json('subscription', 'customer_details_missing', detail: ['buyer_address']), _json('new', 'new')],
      'expenses': [_json('expense_schedule', 'refused', detail: [DkCode.dkn01])],
      'failed_runs': [_json('invoice_run', 'server_fault', detail: ['fault'], member: null)],
    });
    expect(read.lastRun?.issued, 2);
    expect(read.lastRun?.day, DateTime(2026, 10, 30));
    expect(read.notIssued.first.detail, ['buyer_address']);
    expect(read.notIssued.last.kind, NotIssuedKind.unknown);
    expect(read.notIssued.last.reason, NotIssuedReason.unknown);
    expect(read.expenses, hasLength(1));
    expect(read.failedRuns.single.memberId, isNull);
    expect(BillingRunOverview.fromJson(const {'last_run': null}).lastRun, isNull);
  });

  test('a customer the month to invoice counts is not counted a second time', () {
    final rows = [NotIssued.fromJson(_json('usage', 'approval_required'))];
    expect(notIssuedBesideMonth(rows, monthPeriod: '2026-11', monthCustomers: {'m1'}), isEmpty);
    expect(notIssuedBesideMonth(rows, monthPeriod: '2026-10', monthCustomers: {'m1'}), rows);
    final todo = todoOf(const [], mode: ReminderMode.byHand, runs: (notIssued: 1, notThrough: 2));
    expect(
      [for (final t in todo) (t.kind, t.tally.count)],
      [(TodoKind.notIssued, 1), (TodoKind.notThrough, 2)],
      reason: 'failed runs and planned expenses have their own line',
    );
  });

  test('each reason leads to one step', () {
    NotIssuedStep step(String kind, String code, {bool mayFix = true, String? member = 'm1'}) =>
        notIssuedStepOf(NotIssued.fromJson(_json(kind, code, member: member)), mayFixBusiness: mayFix);
    expect(step('subscription', 'customer_details_missing'), NotIssuedStep.openCustomer);
    expect(step('subscription', 'business_details_missing'), NotIssuedStep.openBusiness);
    expect(step('subscription', 'business_details_missing', mayFix: false), NotIssuedStep.issue);
    expect(step('usage', 'approval_required'), NotIssuedStep.askApproval);
    expect(step('usage', 'server_fault'), NotIssuedStep.issue);
    expect(step('studio_subscription', 'refused'), NotIssuedStep.runAgain);
    expect(step('expense_schedule', 'refused'), NotIssuedStep.openPlannedExpenses);
    expect(step('invoice_run', 'server_fault', member: null), NotIssuedStep.runAgain);
  });

  test('in the Demo the row goes once the invoice is there', () async {
    final money = DemoMoney();
    final period = money.statement.period;
    money.runOverview = BillingRunOverview(
      notIssued: [
        NotIssued(
          memberId: 'member-1',
          name: 'Ada',
          kind: NotIssuedKind.subscription,
          subjectId: 'member-1',
          period: period,
          reason: NotIssuedReason.customerDetailsMissing,
        ),
      ],
    );
    expect((await money.billing.fetchRunOverview('ws-1')).notIssued, hasLength(1));
    await money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1',
      memberId: 'member-1',
      period: period,
      kind: InvoiceKind.subscription,
    );
    expect((await money.billing.fetchRunOverview('ws-1')).notIssued, isEmpty);
  });

  testWidgets('the list names the missing detail and offers one button per row', (tester) async {
    await _show(
      tester,
        (_) => BillingRunOverview(
          notIssued: [
            NotIssued.fromJson(_json('subscription', 'customer_details_missing', detail: ['buyer_address'])),
          ],
        ),
    );
    await tester.pump();
    expect(find.text('Ada'), findsOneWidget);
    expect(find.textContaining("The customer's postal address"), findsOneWidget);
    expect(find.text('Open customer'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });

  testWidgets('issuing asks first; leaving the question issues nothing and keeps the row', (tester) async {
    final row = NotIssued.fromJson(_json('usage', 'server_fault', detail: ['fault']));
    await _show(tester, (_) => BillingRunOverview(notIssued: [row]));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('not-issued-step-${row.id}')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(NotIssuedConfirm), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('not-issued-cancel')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('not-issued-confirm')), findsNothing);
    expect(find.text('Ada'), findsOneWidget);
  });

  testWidgets('a failed read is said and read again on request; empty says so', (tester) async {
    var fails = true;
    await _show(tester, (_) async => fails ? throw StateError('down') : BillingRunOverview.none);
    await tester.pump();
    expect(find.text('Nothing is left to issue here.'), findsNothing);
    fails = false;
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    await tester.pump();
    expect(find.text('Nothing is left to issue here.'), findsOneWidget);
  });
}
