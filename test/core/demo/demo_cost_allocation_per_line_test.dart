// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5208 — the Demo spreads each cost line once, as `kpi_cost_allocation`
// version 2 (1216) does, with the figures of pgTAP 910 and 911: a month and
// the range holding it give the same cents, a line naming its resource is
// placed on it, a line naming only its site and spread by no rule is placed
// on the site, and the lines behind an amount name their rule and revision.
import 'package:deskilo/core/demo/data/demo_cost_allocation_repository.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';

PurchaseDetail _bill(
  String id,
  DateTime dated,
  int cents, {
  String category = 'Cleaning',
  PurchaseKind kind = PurchaseKind.bill,
  String? siteId,
  String? levelId,
}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: kind,
    state: PurchaseState.approved,
    category: category,
    reference: id,
    currency: 'EUR',
    receivedOn: dated,
    originalDate: dated,
  ),
  revision: 1,
  lines: [
    PurchaseLine(
      lineNo: 1,
      description: category,
      grossCents: cents,
      recognitionKind: 'operating',
      costSiteId: siteId,
      resourceKind: levelId == null ? null : 'level',
      resourceId: levelId,
    ),
  ],
  sources: const [],
);

AllocationWeight _level(String id, int weight) =>
    AllocationWeight(resourceKind: 'level', resourceId: id, weight: weight);

DemoCostAllocationRepository _repo(List<PurchaseDetail> bills) {
  final purchases = FakePurchaseRepository();
  bills.forEach(purchases.add);
  return DemoCostAllocationRepository(
    purchases: purchases,
    plan: FakeFloorPlanRepository()
      ..levels.addAll(const [
        Level(
          id: 'level-a',
          workspaceId: _ws,
          name: 'A',
          sortOrder: 0,
          siteId: 'site-1',
        ),
        Level(
          id: 'level-b',
          workspaceId: _ws,
          name: 'B',
          sortOrder: 1,
          siteId: 'site-1',
        ),
        Level(
          id: 'level-c',
          workspaceId: _ws,
          name: 'C',
          sortOrder: 2,
          siteId: 'site-2',
        ),
      ]),
    currencyOf: (_) => 'EUR',
    siteNameOf: (id) => id == 'site-1' ? 'Rue Haute' : 'Quai Bas',
    now: DateTime(2026, 12, 19),
  );
}

Future<AllocationRule> _rule(
  DemoCostAllocationRepository r,
  List<AllocationWeight> weights, {
  String? line,
  String id = 'request',
  String? ruleId,
  int expected = 0,
  bool retired = false,
}) => r.save(
  _ws,
  ruleId: ruleId,
  expectedRevision: expected,
  draft: AllocationRuleDraft(
    category: line == null ? 'Cleaning' : '',
    purchaseLineId: line,
    effectiveFrom: DateTime(2026),
    basis: 'equal levels',
    weights: weights,
    retired: retired,
  ),
  requestId: id,
);

Future<String> _shares(
  DemoCostAllocationRepository r,
  String from,
  String to,
) async => [
  for (final x in (await r.summary(_ws, fromMonth: from, toMonth: to)).resources)
    x.allocatedMinor,
].join('/');

void main() {
  test('reproduction: a month and the range holding it give the same cents',
      () async {
    final r = _repo([
      _bill('jan', DateTime(2026, 1, 15), 100),
      _bill('feb', DateTime(2026, 2, 15), 100),
    ]);
    await _rule(r, [_level('level-a', 1), _level('level-b', 1), _level('level-c', 1)]);
    expect(await _shares(r, '2026-01', '2026-01'), '34/33/33');
    expect(await _shares(r, '2026-02', '2026-02'), '34/33/33');
    expect(
      await _shares(r, '2026-01', '2026-02'),
      '68/66/66',
      reason: 'the sum of the months, never 2.00 spread once (67/67/66)',
    );
  });

  test('0.01 over three goes to the first; a credit note keeps its sign',
      () async {
    final r = _repo([
      _bill('mar', DateTime(2026, 3, 10), 1),
      _bill('apr', DateTime(2026, 4, 10), 100, kind: PurchaseKind.creditNote),
    ]);
    await _rule(r, [_level('level-a', 1), _level('level-b', 1), _level('level-c', 1)]);
    expect(await _shares(r, '2026-03', '2026-03'), '1');
    expect(await _shares(r, '2026-04', '2026-04'), '-34/-33/-33');
  });

  test('a line naming its level is placed on it; one naming only its site '
      'and spread by no rule is placed on the site', () async {
    final r = _repo([
      _bill('placed', DateTime(2026, 3, 5), 20000, levelId: 'level-b'),
      _bill('rent', DateTime(2026, 3, 5), 30000,
          category: 'Rent', siteId: 'site-2'),
      _bill('spread', DateTime(2026, 3, 5), 100),
    ]);
    await _rule(r, [_level('level-a', 1), _level('level-b', 1)]);
    final k = await r.summary(_ws, fromMonth: '2026-03', toMonth: '2026-03');
    expect(
      [for (final x in k.resources) '${x.allocatedMinor}:${x.placedMinor}'],
      ['50:0', '20050:20000'],
    );
    expect(
      [k.directMinor, k.placedMinor, k.sharedMinor, k.unallocatedMinor],
      [50000, 50000, 100, 0],
    );
    expect(
      [for (final s in k.sites) '${s.name}:${s.placedMinor}:${s.resourcesMinor}'],
      ['Rue Haute:0:20100', 'Quai Bas:30000:0'],
    );
    final site = await r.lines(
      _ws,
      fromMonth: '2026-03',
      toMonth: '2026-03',
      resourceKind: 'site',
      resourceId: 'site-2',
    );
    expect(site.lines.single.outcome, AllocationOutcome.site);
    expect(site.lines.single.shareMinor, 30000);

    // A line rule on the placed line: a conflict; retired, the place again.
    final line = DemoCostAllocationRepository.lineKey('placed', 1);
    final lr = await _rule(r, [_level('level-a', 1)], line: line, id: 'l');
    final both = await r.summary(_ws, fromMonth: '2026-03', toMonth: '2026-03');
    expect(both.conflictingLines, 1);
    expect(both.unallocatedMinor, 20000);
    await _rule(r, const [], line: line, id: 'stop', ruleId: lr.ruleId,
        expected: 1, retired: true);
    final back = await r.summary(_ws, fromMonth: '2026-03', toMonth: '2026-03');
    expect(back.conflictingLines, 0);
    expect(back.resources.last.allocatedMinor, 20050);
  });

  test('the lines behind an amount name their document, rule and revision',
      () async {
    final r = _repo([
      _bill('jan', DateTime(2026, 1, 15), 100),
      _bill('feb', DateTime(2026, 2, 15), 100),
    ]);
    final rule = await _rule(
      r,
      [_level('level-a', 1), _level('level-b', 1), _level('level-c', 1)],
    );
    final jan = await r.lines(
      _ws,
      fromMonth: '2026-01',
      toMonth: '2026-01',
      resourceKind: 'level',
      resourceId: 'level-a',
    );
    final only = jan.lines.single;
    expect(
      [only.shareMinor, only.purchaseId, only.ruleId, only.revision],
      [34, 'jan', rule.ruleId, 1],
    );
    final both = await r.lines(
      _ws,
      fromMonth: '2026-01',
      toMonth: '2026-02',
      resourceKind: 'level',
      resourceId: 'level-a',
    );
    expect(both.lines.fold<int>(0, (s, l) => s + l.shareMinor!), 68);
    expect(both.truncated, isFalse);
  });
}
