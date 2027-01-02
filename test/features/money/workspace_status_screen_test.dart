// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #934 — the treasurer's view reads the database's status and prints it.
import 'dart:async';

import 'package:deskilo/app/system_date_wiring.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/kit/dashboard_grid.dart';
import 'package:deskilo/core/ui/with_business_time.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/workspace_status.dart';
import 'package:deskilo/features/money/presentation/screens/workspace_status_screen.dart';
import 'package:deskilo/features/money/presentation/status_report_data.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_clock_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

/// The time of the business: the real one until its date is known.
class _Moved implements Clock {
  DateTime at = kTestNow;

  @override
  DateTime now() => at;
}

void main() {
  // the app's own start reads the names of the months; a test without a page does it here
  setUpAll(initializeDateFormatting);

  testWidgets('the totals, the net and the members come from the status',
      (tester) async {
    final money = DemoMoney()
      ..status = const WorkspaceStatus(
        from: '2026-07', to: '2026-09', currency: 'EUR',
        invoicedCents: 185000, creditNotesCents: 12000,
        paymentsMatchedCents: 160000, paymentsReceivedCents: 160000,
        reimbursedCents: 8640,
        members: [
          StatusMemberRow(memberId: 'm1', name: 'Ma Petite Entreprise', memberNumber: 'M-0001', subscriptionPct: 50, invoicedCents: 30000, paidCents: 30000),
        ],
      );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, workspace: FakeWorkspaceRepository.withWorkspace()),
        testReadyWorkspaceContext(),
      ],
      child: const MaterialApp(home: WorkspaceStatusScreen()),
    ));
    await tester.pumpAndSettle();
    // what was invoiced, the credit notes taken off as on every other page; they are named beside it
    String figure(String key) => tester.widget<KpiTile>(find.byKey(ValueKey(key))).figure;
    expect((figure('status-invoiced'), figure('status-credit-notes')), ('€1,730.00', '-€120.00'));
    // net = 185000 − 12000 − 8640 − 0 = 164360
    expect(find.textContaining('1,643.60'), findsOneWidget);
    expect(find.byKey(const ValueKey('status-member-m1')), findsOneWidget);
    expect(find.text('Ma Petite Entreprise'), findsOneWidget);
    expect(find.byKey(const ValueKey('status-print')), findsOneWidget);
    // the printed report says the amounts of the page
    final page = tester.element(find.byType(WorkspaceStatusScreen));
    final printed = workspaceStatusReportData(page, page as WidgetRef, money.status!);
    expect((printed['status_invoiced'], printed['status_net']), ('€1,730.00', '€1,643.60'));
    expect((printed['lines']! as List<Map<String, Object?>>).first['amount'], '€1,730.00');
  });

  testWidgets('opened before the date of the test business is known, it offers the months of that date', (tester) async {
    final clock = _Moved(), date = Completer<({WorkspaceClock clock, DateTime heard})?>();
    final businesses = FakeWorkspaceRepository.withWorkspace();
    businesses.workspaces[0] = businesses.workspaces[0].copyWith(environment: 'dev');
    final workspace = businesses.workspaces[0];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...standardTestOverrides(money: DemoMoney(), workspace: businesses, clock: clock),
        workspaceClockProvider.overrideWith((ref, id) => date.future),
        ...systemDateFromApp,
      ],
      child: const MaterialApp(home: WithBusinessTime(child: WorkspaceStatusScreen())),
    ));
    await tester.pump();
    await tester.pump();
    final at = clock.at = DateTime.utc(2027, 1, 31, 15, 30);
    date.complete((clock: WorkspaceClock(workspaceId: workspace.id, revision: 1, timezone: 'Europe/Paris', now: at, realNow: kTestNow, chosenAt: at), heard: kTestNow));
    await tester.pumpAndSettle();
    expect(find.textContaining('Jan 2027'), findsWidgets);
  });

  testWidgets('#4864 — a member the status leaves unnamed is named as the '
      'member lists name them; a named one keeps its name', (tester) async {
    final money = DemoMoney()
      ..status = const WorkspaceStatus(
        from: '2026-03', to: '2026-05', currency: 'EUR',
        creditsGrantedCents: 12000,
        members: [
          StatusMemberRow(memberId: 'm1', name: 'Ada Lovelace'),
          StatusMemberRow(memberId: 'm2', name: ''),
          StatusMemberRow(memberId: 'm3', name: ' ', creditsCents: 12000),
        ],
      );
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'m1': 'Someone else', 'm2': 'Studio Nord', 'm3': 'Farid Haddad'};
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(money: money, workspace: workspace),
      child: const MaterialApp(home: WorkspaceStatusScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('Someone else'), findsNothing, reason: 'the status named her');
    expect(find.text('Studio Nord'), findsOneWidget);
    expect(find.text('Farid Haddad'), findsOneWidget);
  });

  test('#4864 — namedFrom fills only the blank rows and keeps every figure', () {
    const status = WorkspaceStatus(
      from: '2026-03', to: '2026-05', currency: 'EUR', invoicedCents: 167365,
      creditsGrantedCents: 12000, reimbursedCents: 2000,
      members: [
        StatusMemberRow(memberId: 'm1', name: 'Ada'),
        StatusMemberRow(memberId: 'm2', name: '', invoicedCents: 12000),
        StatusMemberRow(memberId: 'm4', name: ''),
      ],
    );
    expect(status.hasUnnamedMember, isTrue);
    final named = status.namedFrom({'m2': 'Studio Nord'});
    expect([for (final m in named.members) m.name], ['Ada', 'Studio Nord', '']);
    expect(named.members[1].invoicedCents, 12000);
    expect(named.netCents, status.netCents);
    expect(named.hasUnnamedMember, isTrue, reason: 'a member nobody can name stays blank, never invented');
  });

  testWidgets('#3742 — the first print of a session reads the template it '
      'never read, then prints: no exception, no message', (tester) async {
    var reads = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: DemoMoney(),
          workspace: FakeWorkspaceRepository.withWorkspace(),
        ),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.invoicePdfTemplate,
        }),
        invoicePdfTemplateProvider.overrideWith((ref) async {
          reads++;
          return InvoicePdfTemplate.empty;
        }),
      ],
      child: const MaterialApp(home: WorkspaceStatusScreen()),
    ));
    await tester.pumpAndSettle();
    expect(reads, 0, reason: 'the screen itself never reads the template');
    await tester.tap(find.byKey(const ValueKey('status-print')));
    await tester.pumpAndSettle();
    expect(reads, 1, reason: 'the print read it before drawing');
    expect(find.byKey(const ValueKey('print-read-retry')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
