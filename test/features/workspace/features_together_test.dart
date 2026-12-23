// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Switch on together": the rows chosen, with what they need, in one write; and all of them as they were when the
// switches moved meanwhile.
import 'package:deskilo/features/workspace/application/feature_switch.dart';
import 'package:deskilo/features/workspace/domain/feature_lifecycle.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/features_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _off = {'stockManagement': false, 'stockLots': false, 'stockReorder': false, 'supplyExpenses': false};

/// The page Features at [width], with "Switch on together" open over it.
Future<FakeWorkspaceRepository> _open(
  WidgetTester tester, {
  double width = 1440,
  Map<WorkspaceFeature, FeatureAssessment> assessments = featureAssessments,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: _off);
  await pumpApp(tester, FeaturesScreen(assessments: assessments), overrides: standardTestOverrides(workspace: workspace));
  await tester.pumpAndSettle();
  await _tap(tester, 'features-together');
  return workspace;
}

/// Brings the control [key] into view and presses it.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  test('one plan for several: what each needs, and one read-set', () {
    final plan = planFeaturesTogether(
      raw: {WorkspaceFeature.moneyTab},
      features: [WorkspaceFeature.stockLots, WorkspaceFeature.stockReorder],
      needsOptIn: (f) => f == WorkspaceFeature.stockLots,
    );
    expect(plan.flags, containsPair('stockManagement', true));
    expect(plan.flags, containsPair('stockLots', true));
    expect(plan.flags, containsPair('stockReorder', true));
    expect(plan.expected['stockManagement'], isFalse);
    expect(plan.alsoOn, contains(WorkspaceFeature.stockManagement));
    expect(plan.needsConsent, [WorkspaceFeature.stockLots]);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} px the chosen functions come on in one write', (tester) async {
      final workspace = await _open(tester, width: width);
      final before = workspace.flagWrites.length;
      await _tap(tester, 'features-together-stockLots');
      await _tap(tester, 'features-together-supplyExpenses');
      await _tap(tester, 'features-together-save');
      expect(find.byKey(const ValueKey('feature-opt-in')), findsNothing, reason: 'beta asks nothing');
      expect(workspace.flagWrites, hasLength(before + 1));
      expect(workspace.flagWrites.last, containsPair('stockLots', true));
      expect(workspace.flagWrites.last, containsPair('stockManagement', true), reason: 'the lots need the stock');
      expect(workspace.flagWrites.last, containsPair('supplyExpenses', true));
      expect(find.byKey(const ValueKey('features-together-save')), findsNothing, reason: 'closed');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('switches that moved meanwhile leave all as they were, and the owner hears it', (tester) async {
    final workspace = await _open(tester);
    await _tap(tester, 'features-together-stockLots');
    // somebody else switches the stock on while the task is open
    await workspace.setFeatureFlags('ws-1', const {'stockManagement': true});
    final before = workspace.flagWrites.length;
    await _tap(tester, 'features-together-save');
    expect(workspace.flagWrites, hasLength(before));
    expect(find.textContaining('changed meanwhile'), findsOneWidget);
    expect(find.byKey(const ValueKey('features-together-save')), findsOneWidget, reason: 'the task stays open');
  });

  testWidgets('an alpha function among them asks its question; without a yes nothing is written', (tester) async {
    final workspace = await _open(tester, assessments: {
      ...featureAssessments,
      WorkspaceFeature.supplyExpenses:
          const FeatureAssessment(maturity: FeatureMaturity.alpha, rationale: 'fixture', evidence: ['booking']),
    });
    final before = workspace.flagWrites.length;
    await _tap(tester, 'features-together-supplyExpenses');
    await _tap(tester, 'features-together-save');
    expect(find.byKey(const ValueKey('feature-opt-in')), findsOneWidget);
    await _tap(tester, 'feature-opt-in-cancel');
    expect(workspace.flagWrites, hasLength(before));
  });

  testWidgets('with nothing ticked nothing is written', (tester) async {
    final workspace = await _open(tester);
    final before = workspace.flagWrites.length;
    await _tap(tester, 'features-together-save');
    expect(workspace.flagWrites, hasLength(before));
    expect(find.byKey(const ValueKey('features-together-save')), findsOneWidget);
  });
}
