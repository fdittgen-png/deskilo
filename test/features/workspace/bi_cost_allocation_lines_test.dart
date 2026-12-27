// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5208 — the cost allocation's version 2 as the app reads it (1216): the
// placed part, the sites never added to the resources, and the lines behind
// an amount, opened from the card.
import 'package:deskilo/features/workspace/domain/cost_allocation_rules.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/presentation/widgets/cost_allocation_lines_dialog.dart';
import 'package:deskilo/features/workspace/providers/cost_allocation_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

Map<String, Object?> _v2() => {
  'kpi': 'finance.cost_allocation',
  'version': 2,
  'from': '2026-03',
  'to': '2026-03',
  'currency': 'EUR',
  'operating_costs_minor': '51100',
  'direct_minor': '50000',
  'shared_minor': '1100',
  'placed_minor': '50000',
  'unallocated_minor': '0',
  'conflicting_lines': 0,
  'resources': [
    {
      'resource_kind': 'desk',
      'resource_id': 'desk-1',
      'name': 'Desk 1',
      'allocated_minor': '550',
      'placed_minor': '0',
      'rules': [
        {'rule_id': 'rule-1', 'revision': 1},
      ],
    },
    {
      'resource_kind': 'desk',
      'resource_id': 'desk-2',
      'name': 'Desk 2',
      'allocated_minor': '20550',
      'placed_minor': '20000',
      'rules': [
        {'rule_id': 'rule-1', 'revision': 1},
      ],
    },
  ],
  'sites': [
    {
      'site_id': 'site-2',
      'name': 'Quai Bas',
      'placed_minor': '30000',
      'resources_minor': '0',
    },
  ],
  'rules': const <Object?>[],
  'quality': const <String>[],
  'reasons': const <String>[],
  'computed_at': '2026-05-02T10:00:00Z',
};

Map<String, Object?> _lines() => {
  'currency': 'EUR',
  'line_count': 2,
  'limit': 200,
  'truncated': false,
  'lines': [
    {
      'purchase_line_id': 'line-1',
      'purchase_id': 'bill-1',
      'line_no': 1,
      'description': 'Cleaning',
      'reference': 'P-3',
      'dated': '2026-03-05',
      'line_cost_minor': '100',
      'share_minor': '50',
      'outcome': 'rule',
      'rule_id': 'rule-1',
      'revision': 1,
      'basis': 'Equal desks',
      'resource_kind': 'desk',
      'resource_id': 'desk-2',
    },
    {
      'purchase_line_id': 'line-2',
      'purchase_id': 'bill-2',
      'line_no': 1,
      'description': 'Fitting',
      'reference': 'P-1',
      'dated': '2026-03-05',
      'line_cost_minor': '20000',
      'share_minor': '20000',
      'outcome': 'placed',
      'rule_id': null,
      'revision': null,
      'basis': null,
      'resource_kind': 'desk',
      'resource_id': 'desk-2',
    },
  ],
};

void main() {
  test('version 2: the placed part and the sites are read exactly; a '
      'version 1 answer placed nothing', () {
    final k = costAllocationFromJson(_v2());
    expect(k.placedMinor, 50000);
    expect(k.resources.last.placedMinor, 20000);
    expect(k.sites.single.name, 'Quai Bas');
    expect(k.sites.single.placedMinor, 30000);
    expect(
      k.allocatedMinor,
      k.operatingCostsMinor,
      reason: 'the site\'s placed line is direct: nothing is unallocated',
    );
    final v1 = costAllocationFromJson(
      {..._v2()}
        ..remove('placed_minor')
        ..remove('sites'),
    );
    expect(v1.placedMinor, 0);
    expect(v1.sites, isEmpty);
    expect(v1.quality, isNot(contains(KpiQuality.unavailable)));
    final inexact = costAllocationFromJson({..._v2(), 'placed_minor': '1.5'});
    expect(inexact.quality, contains(KpiQuality.unavailable));
  });

  test('the lines behind an amount: rule and revision, or the place', () {
    final l = costAllocationLinesFromJson(_lines());
    expect(l.lineCount, 2);
    expect(l.lines.first.outcome, AllocationOutcome.rule);
    expect(l.lines.first.revision, 1);
    expect(l.lines.first.dated, DateTime(2026, 3, 5));
    expect(l.lines.last.outcome, AllocationOutcome.placed);
    expect(l.lines.last.ruleId, isNull);
    expect(
      AllocationOutcome.of('later'),
      AllocationOutcome.unknown,
      reason: 'a way this app does not know is no rule',
    );
  });

  testWidgets('the dialog lists the resources and the sites; opening one '
      'reads its lines', (tester) async {
    final repo = _Lines();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(
            workspace: FakeWorkspaceRepository.withWorkspace(),
          ),
          costAllocationRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: CostAllocationLinesDialog(kpi: costAllocationFromJson(_v2())),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Desk 1'), findsOneWidget);
    expect(find.text('Quai Bas'), findsOneWidget);
    expect(repo.asked, isEmpty, reason: 'nothing is read before it opens');
    await tester.tap(find.byKey(const ValueKey('allocation-lines-desk-desk-2')));
    await tester.pumpAndSettle();
    expect(repo.asked.toSet(), {'2026-03 2026-03 desk desk-2'});
    expect(find.textContaining('P-3'), findsOneWidget);
    expect(find.text('Equal desks, revision 1'), findsOneWidget);
    expect(find.text('The line names this place'), findsOneWidget);
  });

  testWidgets('a part a rule left on a site names the rule', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
          costAllocationRepositoryProvider.overrideWithValue(_OnSite()),
        ],
        child: MaterialApp(home: Scaffold(body: CostAllocationLinesDialog(kpi: costAllocationFromJson(_v2())))),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quai Bas'));
    await tester.pumpAndSettle();
    expect(find.text('By site, revision 2; stays on the site, which has no room'), findsOneWidget);
    expect(find.text('Placed on the site'), findsNothing);
  });

  testWidgets('no amount: the button is not offered', (tester) async {
    final empty = costAllocationFromJson({
      ..._v2(),
      'resources': const <Object?>[],
      'sites': const <Object?>[],
    });
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: CostAllocationLinesButton(kpi: empty))),
    );
    expect(find.byKey(const ValueKey('allocation-lines')), findsNothing);
  });
}

/// Answers one part that a rule left on a site without rooms.
class _OnSite extends _Lines {
  @override
  Future<CostAllocationLines> lines(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
    required String resourceKind,
    required String resourceId,
  }) async => CostAllocationLines(
    currency: 'EUR',
    lineCount: 1,
    truncated: false,
    lines: [
      CostAllocationLine(
        purchaseLineId: 'line-9', purchaseId: 'bill-9', lineNo: 1, description: 'Rent', reference: 'P-9',
        dated: DateTime(2026, 3, 5), lineCostMinor: 5000, shareMinor: 5000, outcome: AllocationOutcome.rule,
        ruleId: 'r-9', revision: 2, basis: 'By site', resourceKind: 'site', resourceId: resourceId,
      ),
    ],
  );
}

/// Answers [_lines] for any resource, and records what was asked.
class _Lines implements CostAllocationRepository {
  @override
  Future<LeaseRentSpread> rentSpread(String workspaceId, String leaseId) => throw UnimplementedError();

  final asked = <String>[];

  @override
  Future<CostAllocationLines> lines(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
    required String resourceKind,
    required String resourceId,
  }) async {
    asked.add('$fromMonth $toMonth $resourceKind $resourceId');
    return costAllocationLinesFromJson(_lines());
  }

  @override
  Future<CostAllocationKpi> summary(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async => costAllocationFromJson(_v2());

  @override
  Future<List<AllocationRule>> rules(String workspaceId) async => const [];

  @override
  Future<AllocationRule> save(
    String workspaceId, {
    required String? ruleId,
    required int expectedRevision,
    required AllocationRuleDraft draft,
    required String requestId,
  }) => throw UnimplementedError();
}
