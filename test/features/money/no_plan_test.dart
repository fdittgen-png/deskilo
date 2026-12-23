// SPDX-License-Identifier: AGPL-3.0-or-later
//
// My finances and Settings for a member without a plan: no fee and no
// half-days, "You have no plan" and the balance; what was used and is priced
// for itself is still there.
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bill_view.dart';
import 'package:deskilo/features/money/presentation/widgets/bill_view_cards.dart';
import 'package:deskilo/features/money/presentation/widgets/my_membership_plan_tile.dart';
import 'package:deskilo/features/money/presentation/widgets/statement_desk.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/read_probe.dart';

const _none = Statement(
  period: '2026-05',
  subscriptionPct: 0,
  feeCents: 0,
  includedHalfDays: 0,
  openDays: 21,
  usedHalfDays: 0,
  extraHalfDays: 0,
  overageCents: 0,
  creditsCents: 0,
  balanceCents: 0,
);

Widget _bill(Statement statement) => Scaffold(
  body: SingleChildScrollView(
    child: BillView(
      statement: statement,
      ledger: const [],
      pendingMoneyEvents: const [],
      currencyCode: 'EUR',
      memberId: 'member-1',
      nowPeriod: statement.period,
    ),
  ),
);

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the bill says there is no plan and a balance of zero '
        '(${width.toInt()} wide)', (tester) async {
      await pumpStateScreen(tester, _bill(_none),
          overrides: standardTestOverrides(), size: Size(width, 900));
      await tester.pumpAndSettle();
      expect(find.text('You have no plan'), findsOneWidget);
      expect(find.textContaining('€0.00'), findsOneWidget);
      expect(find.byKey(const Key('entitlement-card')), findsNothing);
      expect(find.byType(BillSubscriptionCard), findsNothing);
      expect(find.textContaining('half-days'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the month at the desk says it too (${width.toInt()} wide)',
        (tester) async {
      await pumpStateScreen(
        tester,
        const Scaffold(
          body: StatementDesk(statement: _none, currencyCode: 'EUR'),
        ),
        overrides: standardTestOverrides(),
        size: Size(width, 900),
      );
      await tester.pumpAndSettle();
      expect(find.text('You have no plan'), findsOneWidget);
      expect(find.byKey(const ValueKey('statement-desk-used')), findsNothing);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('statement-desk-balance')))
            .data,
        '€0.00',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a priced desk is still on the bill of a member without a plan',
      (tester) async {
    await pumpStateScreen(
      tester,
      _bill(_none.copyWith(deskSupplementCents: 800, balanceCents: -800)),
      overrides: standardTestOverrides(),
    );
    await tester.pumpAndSettle();
    expect(find.text('You have no plan'), findsOneWidget);
    expect(find.text('−€8.00'), findsOneWidget);
    expect(find.textContaining('0%'), findsNothing);
  });

  testWidgets('half-days granted without a plan are counted', (tester) async {
    await pumpStateScreen(
      tester,
      _bill(_none.copyWith(grantedHalfDays: 4, remainingHalfDays: 4)),
      overrides: standardTestOverrides(),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('entitlement-card')), findsOneWidget);
  });

  testWidgets('with a plan nothing changes', (tester) async {
    await pumpStateScreen(
      tester,
      _bill(_none.copyWith(
        subscriptionPct: 50,
        feeCents: 15000,
        includedHalfDays: 21,
        balanceCents: -15000,
      )),
      overrides: standardTestOverrides(),
    );
    await tester.pumpAndSettle();
    expect(find.text('You have no plan'), findsNothing);
    expect(find.byType(BillSubscriptionCard), findsOneWidget);
    expect(find.byKey(const Key('entitlement-card')), findsOneWidget);
  });

  for (final (share, shown) in [(0, findsNothing), (50, findsOneWidget)]) {
    testWidgets('Settings shows a plan of $share% as it is', (tester) async {
      final period = currentPeriod(kTestNow);
      await pumpStateScreen(
        tester,
        const Scaffold(body: MyMembershipPlanTile(memberId: 'member-1')),
        overrides: [
          ...standardTestOverrides(),
          memberStatementProvider('member-1', period).overrideWith(
            (ref) async =>
                _none.copyWith(subscriptionPct: share, grantedHalfDays: 4),
          ),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-membership-plan')), shown);
    });
  }
}
