// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A member who chooses a day package without a price reads why it is not bought and where to ask for more time; nothing
// is recorded. The way it names is on the same page.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/workspace/domain/overage_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/money_screen.dart' show pumpMoney;

void main() {
  testWidgets('a package without a price is refused in plain words, with the request for half-days', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember = workspace.myMember.copyWith(overagePolicy: OveragePolicy.package);
    final money = DemoMoney();
    final index = money.packages.indexWhere((p) => p.id == 'package-5');
    money.packages[index] = money.packages[index].copyWith(priceCents: 0);
    await pumpMoney(tester, money: money, workspace: workspace);

    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.byKey(const ValueKey('buy-package-button')), 200, scrollable: list);
    await tester.tap(find.byKey(const ValueKey('buy-package-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5-day pack'));
    await tester.pumpAndSettle();

    expect(find.textContaining('This package has no price'), findsOneWidget);
    expect(find.textContaining('“Request extra half-days” in My finances'), findsOneWidget);
    expect(money.boughtPackages, isEmpty);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('quota-request-button')), 200, scrollable: list);
    expect(find.byKey(const ValueKey('quota-request-button')), findsOneWidget);
  });
}
