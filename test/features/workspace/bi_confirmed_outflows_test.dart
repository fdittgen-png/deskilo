// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5294 — beside the payments recorded as made, what the bank confirmed of
// them: `kpi_purchases_summary` answers `outflows_confirmed_minor`, read over
// the legs that tie bank lines to payments, in the month each payment was
// reported. The card of the recorded payments says how much of it the bank
// confirmed and what confirmed means; a server that does not send the amount
// leaves it unknown, never 0. The Demo reads the same legs: a bill paid from
// one of its bank lines is confirmed by it.
import 'package:deskilo/core/demo/data/kpi_repositories.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/kpi_purchases.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_how_counted.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

const _outflows = 'cash.recorded_outflows';

/// December 2026 as pgTAP 243 reads it: 500.00 reported on 31 Dec and
/// reconciled by a line booked on 2 Jan.
Map<String, Object?> _row({Object? confirmed = '50000', bool sent = true}) => {
  'from': '2026-12',
  'to': '2026-12',
  'currency': 'EUR',
  'ap_outstanding_minor': '0',
  'member_due_minor': '0',
  'pending_count': 0,
  'pending_minor': '0',
  'outflows_minor': '50000',
  'outflows': 1,
  'outflows_confirmed_minor': ?(sent ? confirmed : null),
  'quality': const <String>[],
  'reasons': const ['current_queue'],
  'computed_at': '2027-01-10T10:00:00Z',
};

class _Purchases implements PurchaseKpiRepository {
  _Purchases(this.row);

  final Map<String, Object?> row;

  @override
  Future<PurchaseSummaryKpi> summary(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async => purchaseSummaryFromJson(row);
}

/// The one place this file waits for the frames to settle.
Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle();

Future<void> _pumpCard(WidgetTester tester, Map<String, Object?> row) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(clock: FixedClock(DateTime(2027, 1, 10, 12))),
        purchaseKpiRepositoryProvider.overrideWithValue(_Purchases(row)),
        myPermissionsProvider.overrideWithValue({
          WorkspacePermission.viewAnalytics,
          WorkspacePermission.viewFinances,
        }),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListView(
            children: [
              BiModuleSection(
                module: biModules.firstWhere((m) => m.id == _outflows),
                query: _december,
              ),
              BiHowCounted(
                workspaceId: 'ws-1',
                modules: [biModules.firstWhere((m) => m.id == _outflows)],
                query: _december,
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

/// The month the card shows.
const _december = BiQueryContext(
  period: BiPeriodRef.fixed(BiPeriod(BiGrain.month, 2026, 12)),
);

void main() {
  test('the confirmed amount is read exactly; one that cannot travel '
      'exactly, or a server that does not send it, is unknown', () {
    expect(purchaseSummaryFromJson(_row()).outflowsConfirmedMinor, 50000);
    expect(
      purchaseSummaryFromJson(_row(confirmed: '0')).outflowsConfirmedMinor,
      0,
      reason: 'nothing confirmed is a known 0',
    );
    final inexact = purchaseSummaryFromJson(_row(confirmed: '12.5'));
    expect(inexact.outflowsConfirmedMinor, isNull);
    expect(inexact.reasons, contains('amount_not_exact'));
    final older = purchaseSummaryFromJson(_row(sent: false));
    expect(older.outflowsConfirmedMinor, isNull);
    expect(
      older.outflowsMinor,
      50000,
      reason: 'the recorded figure stays known without the confirmed one',
    );
    expect(older.reasons, isNot(contains('amount_not_exact')));
  });

  testWidgets('December: 500.00 recorded, all of it confirmed by the bank, '
      'and the card says what confirmed means', (tester) async {
    await _pumpCard(tester, _row());
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('bi-module-$_outflows')),
              matching: find.byKey(const ValueKey('bi-value')),
            ),
          )
          .data,
      '€500.00',
    );
    expect(
      find.textContaining(
        '€500.00 of it confirmed by the bank',
        findRichText: true,
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('bi-how-counted')));
    await tester.pump();
    expect(
      find.textContaining(
        'counted in the month the payment was reported',
        findRichText: true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('January: nothing confirmed is said as 0', (tester) async {
    await _pumpCard(tester, _row(confirmed: '0'));
    expect(
      find.textContaining(
        '€0.00 of it confirmed by the bank',
        findRichText: true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('an amount the server did not send is not shown', (
    tester,
  ) async {
    await _pumpCard(tester, _row(sent: false));
    expect(
      find.textContaining('of it confirmed by the bank', findRichText: true),
      findsNothing,
    );
  });

  test('the Demo: a bill paid from one of its bank lines is confirmed by '
      'it, in the month of its payment', () async {
    final now = DateTime.utc(2026, 11, 20);
    final home = DemoFixture.build(now: now).stores.home;
    final bank = home.bank;
    final kpi = DemoPurchaseKpiRepository(
      purchases: home.buying.purchases,
      now: now,
      bankLegs: () => demoBankPaymentLegs(bank),
    );
    final lines = [
      for (final s in await bank.fetchStatements('ws-1'))
        ...await bank.fetchLines(s.id),
    ];
    final line = lines.firstWhere((l) => l.billCandidates.isNotEmpty);
    final bill = line.billCandidates.first;
    final month =
        '${line.valueDate.year}-${line.valueDate.month.toString().padLeft(2, '0')}';
    final before = await kpi.summary(
      'ws-1',
      fromMonth: month,
      toMonth: month,
    );
    await bank.payBill(line.id, bill: bill, requestId: 'confirm-1');
    final after = await kpi.summary('ws-1', fromMonth: month, toMonth: month);
    final paid = line.leftCents < bill.remainingCents
        ? line.leftCents
        : bill.remainingCents;
    expect(after.outflowsMinor! - before.outflowsMinor!, paid);
    expect(
      after.outflowsConfirmedMinor! - before.outflowsConfirmedMinor!,
      paid,
      reason: 'the line carries the whole payment',
    );
    expect(
      after.outflowsConfirmedMinor,
      lessThanOrEqualTo(after.outflowsMinor!),
    );
  });
}
