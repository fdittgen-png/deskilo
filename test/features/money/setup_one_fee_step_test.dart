// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "prices" of a business without places: one amount a month instead of levels and their half days,
// saved the way the fees page saves it, and refused under its field when it is no amount.
import 'package:deskilo/app/routes/setup_run_pages.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/money/domain/fee_band.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_step_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_guide_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// The guide of a business whose only step is its prices, [value] so far.
SetupStatus _prices(SetupStepValue value) => SetupStatus(
  steps: [
    SetupStepStatus(
      step: 'pricing',
      milestone: 'invoice',
      required: true,
      state: value == SetupStepValue.missing ? SetupStepState.needsConfiguration : SetupStepState.ready,
      value: value,
      route: '/setup/step/pricing',
    ),
  ],
);

/// The step beside the guide's list, for a business with places or without, whose stored fees are [fees].
Future<(DemoMoney, FakeLocalSetupRepository)> _pump(
  WidgetTester tester, {
  bool places = false,
  List<int> fees = const [],
}) async {
  final money = DemoMoney();
  money.feeBands
    ..clear()
    ..addAll([
      for (final (i, fee) in fees.indexed)
        FeeBand(
          id: 'b$i',
          workspaceId: 'ws-1',
          fromPct: i * 100 ~/ fees.length,
          toPct: (i + 1) * 100 ~/ fees.length,
          feeCents: fee,
          overageFeeCents: 1500,
        ),
    ]);
  final server = FakeLocalSetupRepository(status: _prices(SetupStepValue.missing));
  await pumpApp(
    tester,
    const Row(
      children: [
        Expanded(child: Material(child: SetupGuideList())),
        Expanded(
          child: SetupStepScreen(stepId: 'pricing', runPages: setupRunPages),
        ),
      ],
    ),
    size: const Size(1000, 2400),
    overrides: standardTestOverrides(
      money: money,
      localSetup: server,
      workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {WorkspaceFeature.placeBooking.dbKey: places}),
    ),
  );
  await tester.pumpAndSettle();
  return (money, server);
}

/// Types [text] as the fee and saves.
Future<void> _save(WidgetTester tester, String text) async {
  await tester.enterText(_key('billing-one-fee-amount'), text);
  await tester.tap(_key('setup-one-fee-save'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the one fee is typed and saved, and the step is done with its amount', (tester) async {
    final (money, server) = await _pump(tester);
    for (final gone in [
      'setup-pricing-level-25',
      'setup-pricing-offer',
      'setup-pricing-open-billing',
      'setup-step-preview',
    ]) {
      expect(_key(gone), findsNothing, reason: gone);
    }
    server.status = _prices(SetupStepValue.set);
    await _save(tester, '50');
    final band = money.feeBands.single;
    expect((band.fromPct, band.toPct, band.feeCents, band.overageFeeCents), (0, 100, 5000, 0));
    expect(find.text('1 of 1 done'), findsOneWidget);
    expect(find.text('€50.00 a month'), findsOneWidget);
  });

  testWidgets('a stored fee stands in the field, and what is not shown stays', (tester) async {
    final (money, _) = await _pump(tester, fees: [4000]);
    expect(find.descendant(of: _key('billing-one-fee-amount'), matching: find.text('40.00')), findsOneWidget);
    await _save(tester, '42.50');
    expect((money.feeBands.single.feeCents, money.feeBands.single.overageFeeCents), (4250, 1500));
  });

  for (final (wrong, said) in const [
    ('fifty', 'Not an amount. Use digits and one decimal separator.'),
    ('', 'Enter an amount.'),
  ]) {
    testWidgets('a fee written as "$wrong" is refused under its field, and corrected it is saved', (tester) async {
      final (money, _) = await _pump(tester, fees: [4000]);
      await _save(tester, wrong);
      expect(find.text(said), findsOneWidget);
      expect(money.feeBands.single.feeCents, 4000);
      await _save(tester, '41');
      expect(find.text(said), findsNothing);
      expect(money.feeBands.single.feeCents, 4100);
    });
  }

  testWidgets('a business with places keeps its levels, and so do several stored fees', (tester) async {
    await _pump(tester, places: true, fees: [4000]);
    expect(_key('setup-pricing-level-25'), findsOneWidget);
    expect(_key('billing-one-fee-amount'), findsNothing);
  });

  testWidgets('several stored fees without places stay as they are, so none is lost', (tester) async {
    await _pump(tester, fees: [1000, 4000]);
    expect(_key('billing-one-fee-amount'), findsNothing);
    expect(_key('setup-pricing-open-billing'), findsOneWidget);
  });
}
