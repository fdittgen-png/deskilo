// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4843 -- the member's Billing tab shows the half-days left in the month's
// allowance, read from the same statement the booking sheet reads, so the
// admin sees the member's figure; a member with no allowance shows no line.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

const _tile = ValueKey('member-allowance-left');

Future<(ProviderContainer, String)> _pumpMemberPage(
  WidgetTester tester,
  DemoMoney money,
) async {
  await tester.binding.setSurfaceSize(const Size(800, 2400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final workspace = FakeWorkspaceRepository.withWorkspace();
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(money: money, workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/member/${workspace.myMember.id}'));
  await tester.pumpAndSettle();
  return (ProviderScope.containerOf(context), workspace.myMember.id);
}

void main() {
  testWidgets('the billing tab shows the month\'s allowance left, the '
      'statement\'s figure', (tester) async {
    final money = DemoMoney();
    money.statement = money.statement.copyWith(
      includedHalfDays: 18,
      grantedHalfDays: 4,
      usedHalfDays: 13,
      remainingHalfDays: 9,
    );
    final (container, member) = await _pumpMemberPage(tester, money);
    final period = currentPeriod(container.read(clockProvider).now());
    final statement = await container.read(
      memberStatementProvider(member, period).future,
    );
    expect(statement!.remainingHalfDays, 9);

    await tester.ensureVisible(find.byKey(_tile));
    expect(
      find.descendant(
        of: find.byKey(_tile),
        matching: find.text('9 half-days left in the allowance this month'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a member without an allowance shows no allowance line', (
    tester,
  ) async {
    final money = DemoMoney();
    money.statement = money.statement.copyWith(
      includedHalfDays: 0,
      grantedHalfDays: 0,
      remainingHalfDays: 0,
    );
    await _pumpMemberPage(tester, money);
    // the billing group is there: its subscription line
    expect(
      find.byKey(const ValueKey('member-page-subscription')),
      findsWidgets,
    );
    expect(find.byKey(_tile), findsNothing);
  });
}
