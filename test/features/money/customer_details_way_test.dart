// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the missing details of somebody who left are entered: with a record as a customer on their page, without one by
// keeping them as a customer, and where the person signed in may not do that the reason stands without a button.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_month_flow.dart';
import 'package:deskilo/features/money/presentation/invoicing/not_issued_list.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/billing_run_overview_providers.dart';
import 'package:deskilo/features/money/providers/former_member_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _row = NotIssued(
  memberId: 'm-gone',
  name: 'Anna Berg',
  kind: NotIssuedKind.usage,
  subjectId: 'm-gone',
  period: '2026-11',
  reason: NotIssuedReason.customerDetailsMissing,
  detail: ['buyer_address'],
);

const _record = BillingParty(subjectId: 'm-gone', revision: 1, status: 'exited', formerMember: true, draft: BillingPartyDraft(company: 'Berg'));

/// Shows [page] in a business that Anna left, for somebody who may keep her as a customer when [mayKeep] is set.
Future<void> _show(
  WidgetTester tester,
  Widget page, {
  List<BillingParty> records = const [],
  bool mayKeep = false,
  MemberStatus status = MemberStatus.exited,
  bool possible = true,
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => page),
      GoRoute(path: Routes.member('m-gone'), builder: (_, _) => const Scaffold(body: Text('their page'))),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: const Size(390, 844),
    overrides: [
      ...standardTestOverrides(money: DemoMoney()..invoiceMissing = ['buyer_address']),
      billingRunOverviewProvider.overrideWith((ref) async => const BillingRunOverview(notIssued: [_row])),
      workspaceMembersProvider.overrideWith(
        (ref) async => [Member(id: 'm-gone', workspaceId: 'ws-1', userId: 'u', isAdmin: false, isOwner: false, status: status)],
      ),
      billingCustomersReadableProvider.overrideWithValue(true),
      billingCustomersProvider.overrideWith((ref, _) async => records),
      mayKeepFormerMembersProvider.overrideWithValue(mayKeep),
      formerMemberFactsProvider.overrideWith(
        (ref, _) async => FormerMemberFacts(record: FormerMemberRecord.none, revision: 0, possible: possible),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

/// The month to invoice, with Anna in it.
Widget _month() => Consumer(
  builder: (context, ref, _) {
    ref.watch(currentWorkspaceProvider);
    return InvoiceMonthFlow(
      period: '2026-11',
      entries: [
        (memberId: 'm-gone', name: 'Anna Berg', totalCents: 5500, kind: InvoiceKind.full, wasMember: (until: DateTime(2026, 11, 14))),
      ],
      currency: 'EUR',
      workspaceId: 'ws-1',
      onFixCustomer: (_) async {},
      onFixBusiness: () async {},
    );
  },
);

final _step = find.byKey(ValueKey('not-issued-step-${_row.id}'));
final _fix = find.byKey(const ValueKey('invoice-month-fix-m-gone'));

Future<void> _press(WidgetTester tester) async {
  await tester.tap(_step);
  await tester.pumpAndSettle();
}

void main() {
  group('a refusal of the run', () {
    testWidgets('of who left without a record: they are kept as a customer', (tester) async {
      await _show(tester, const NotIssuedList(), mayKeep: true);
      expect(find.descendant(of: _step, matching: find.text(_en.formerMemberKeep)), findsOneWidget);
      await _press(tester);
      expect(find.text(_en.formerMemberKeepTitle('Anna Berg')), findsOneWidget);
      expect(find.text('their page'), findsNothing);
    });

    testWidgets('of who left without a record, for somebody who may not keep them: the reason alone', (tester) async {
      await _show(tester, const NotIssuedList());
      expect(find.text('Anna Berg'), findsOneWidget);
      expect(find.textContaining("The customer's postal address"), findsOneWidget);
      expect(_step, findsNothing);
    });

    for (final (name, records, status, possible) in [
      ('who left with a record', const [_record], MemberStatus.exited, true),
      ('who left and cannot be kept', const <BillingParty>[], MemberStatus.exited, false),
      ('a member', const <BillingParty>[], MemberStatus.active, true),
    ]) {
      testWidgets('of $name: their page opens', (tester) async {
        await _show(tester, const NotIssuedList(), records: records, mayKeep: true, status: status, possible: possible);
        await _press(tester);
        expect(find.text('their page'), findsOneWidget);
      });
    }
  });

  group('the list to invoice', () {
    testWidgets('has no Fix that leads nowhere', (tester) async {
      await _show(tester, _month());
      expect(find.byKey(const ValueKey('invoice-month-status-m-gone')), findsOneWidget, reason: 'what is missing is said');
      expect(_fix, findsNothing);
    });

    testWidgets('has a Fix where the details can be entered', (tester) async {
      await _show(tester, _month(), mayKeep: true);
      expect(_fix, findsOneWidget);
    });
  });
}
