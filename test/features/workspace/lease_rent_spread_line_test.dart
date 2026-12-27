// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line of a lease about its rent: every state in words, and what it opens for whoever may change rules.
import 'package:deskilo/features/workspace/domain/cost_allocation_rules.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/cost_allocation_editor.dart';
import 'package:deskilo/features/workspace/presentation/widgets/cost_allocation_rule_form.dart';
import 'package:deskilo/features/workspace/presentation/widgets/lease_rent_spread_line.dart';
import 'package:deskilo/features/workspace/providers/cost_allocation_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
const _line = ValueKey('lease-rent-spread-lease-1');

/// Answers [spread] and one rule, which is retired when [retired].
class _Answers implements CostAllocationRepository {
  _Answers(this.spread, {this.retired = false});

  LeaseRentSpread? spread;
  final bool retired;

  @override
  Future<LeaseRentSpread> rentSpread(String workspaceId, String leaseId) async => spread ?? (throw StateError('no answer'));

  @override
  Future<List<AllocationRule>> rules(String workspaceId) async => [
    AllocationRule(
      ruleId: 'r-1', revision: 3, category: 'Rent', purchaseLineId: null, effectiveFrom: DateTime(2026), effectiveTo: null,
      basis: 'By site', weights: const [], retired: retired,
    ),
  ];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Shows the line over [answers] for somebody who may change rules, or may only read ([reader]).
Future<void> _pump(WidgetTester tester, _Answers answers, {bool reader = false}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
        costAllocationRepositoryProvider.overrideWithValue(answers),
        myPermissionsProvider.overrideWithValue({
          WorkspacePermission.viewFinances,
          WorkspacePermission.viewAnalytics,
          if (!reader) WorkspacePermission.manageBilling,
        }),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: LeaseRentSpreadLine(workspaceId: 'ws-1', leaseId: 'lease-1')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

LeaseRentSpread _spread(String state) => LeaseRentSpread.fromJson({
  'state': state,
  if (state != 'no_bill') ...{'billed_on': '2026-07-02', 'category': 'Rent'},
  if (state == 'rule') ...{'rule_id': 'r-1', 'revision': 1, 'basis': 'By site'},
});

void main() {
  for (final (state, said, opens) in [
    ('no_bill', _en.leaseRentSpreadNoBill, false),
    ('rule', _en.leaseRentSpreadRule('By site'), true),
    ('placed', _en.leaseRentSpreadPlaced, false),
    ('site', _en.leaseRentSpreadSite, false),
    ('conflict', _en.leaseRentSpreadConflict, true),
    ('none', _en.leaseRentSpreadNone, true),
    ('mixed', _en.leaseRentSpreadMixed, true),
    ('something new', _en.leaseRentSpreadUnknown, false),
  ]) {
    testWidgets('the state "$state" is said in words', (tester) async {
      await _pump(tester, _Answers(_spread(state)));
      expect(find.text(said), findsOneWidget);
      expect(tester.widget<ListTile>(find.byKey(_line)).onTap != null, opens);
    });
  }

  testWidgets('it opens the rule in its form', (tester) async {
    await _pump(tester, _Answers(_spread('rule')));
    await tester.tap(find.byKey(_line));
    await tester.pumpAndSettle();
    expect(tester.widget<CostAllocationRuleForm>(find.byType(CostAllocationRuleForm)).rule?.revision, 3);
  });

  testWidgets('a rule retired since the bill, and two rules, open the list', (tester) async {
    await _pump(tester, _Answers(_spread('rule'), retired: true));
    await tester.tap(find.byKey(_line));
    await tester.pumpAndSettle();
    expect(find.byType(CostAllocationRulesDialog), findsOneWidget);
    expect(find.byType(CostAllocationRuleForm), findsNothing);
  });

  testWidgets('whoever may not change rules reads it and opens nothing', (tester) async {
    await _pump(tester, _Answers(_spread('rule')), reader: true);
    expect(find.text(_en.leaseRentSpreadRule('By site')), findsOneWidget);
    expect(tester.widget<ListTile>(find.byKey(_line)).onTap, isNull);
  });

  testWidgets('a failed read is said and read again', (tester) async {
    final answers = _Answers(null);
    await _pump(tester, answers);
    expect(find.byKey(_line), findsNothing);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    answers.spread = _spread('none');
    await tester.tap(find.descendant(of: find.byKey(const ValueKey('read-failure')), matching: find.byType(TextButton)));
    await tester.pumpAndSettle();
    expect(find.text(_en.leaseRentSpreadNone), findsOneWidget);
  });
}
