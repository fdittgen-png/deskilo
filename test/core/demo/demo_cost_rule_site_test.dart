// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo spreads the part of a site as the server does (1449), and its lease says what spreads the rent.
import 'package:deskilo/core/demo/data/demo_cost_allocation_repository.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';

/// An approved bill of [cents] with one operating line.
PurchaseDetail _bill(String id, DateTime day, int cents, {PurchaseKind kind = PurchaseKind.bill}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id, kind: kind, state: PurchaseState.approved, category: 'Rent', reference: id, currency: 'EUR',
    receivedOn: day, originalDate: day,
  ),
  revision: 1,
  lines: [PurchaseLine(lineNo: 1, description: 'Rent', grossCents: cents, recognitionKind: 'operating')],
  sources: const [],
);

/// Quai has three offices on its floor; the floor Loft has one and names no site, so it belongs to Main; Vide has none.
DemoCostAllocationRepository _repo(List<PurchaseDetail> bills, {FakeFloorPlanRepository? floors}) {
  final purchases = FakePurchaseRepository();
  bills.forEach(purchases.add);
  Office office(String id, String level) => Office(
    id: id, workspaceId: _ws, levelId: level, name: id, color: 0, bookableAsWhole: false,
    rect: const GridRect(x: 0, y: 0, w: 4, h: 4),
  );
  return DemoCostAllocationRepository(
    purchases: purchases,
    plan: (floors ?? FakeFloorPlanRepository())
      ..levels.addAll(const [
        Level(id: 'ground', workspaceId: _ws, name: 'Ground', sortOrder: 0, siteId: 'quai'),
        Level(id: 'loft', workspaceId: _ws, name: 'Loft', sortOrder: 1),
      ])
      ..offices.addAll([office('o-3', 'ground'), office('o-1', 'ground'), office('o-2', 'ground'), office('o-9', 'loft')]),
    currencyOf: (_) => 'EUR',
    siteNameOf: (id) => const {'quai': 'Quai', 'vide': 'Vide', 'main': 'Main'}[id] ?? '',
    defaultSiteId: 'main',
    rentBillsOf: (_, lease) async => lease == 'lease-1' ? {for (final b in bills) b.summary.id} : const {},
    now: DateTime(2026, 12, 19),
  );
}

/// Saves a rule for the rent that spreads by [weights], each a kind, a place and a weight.
Future<AllocationRule> _rule(DemoCostAllocationRepository r, List<(String, String, int)> weights, {String request = 'one'}) => r.save(
  _ws,
  ruleId: null,
  expectedRevision: 0,
  draft: AllocationRuleDraft(
    category: 'Rent',
    effectiveFrom: DateTime(2026),
    basis: 'By site',
    weights: [for (final (kind, id, w) in weights) AllocationWeight(resourceKind: kind, resourceId: id, weight: w)],
  ),
  requestId: request,
);

/// What each place received in the months, as "place minor".
String _received(CostAllocationKpi k) => [for (final r in k.resources) '${r.resourceId} ${r.allocatedMinor}'].join(' ');

Future<CostAllocationKpi> _months(DemoCostAllocationRepository r, String from, String to) =>
    r.summary(_ws, fromMonth: from, toMonth: to);

void main() {
  test('100.00 on a site with three offices, and a credit note', () async {
    final r = _repo([
      _bill('a', DateTime(2026, 3, 5), 10000),
      _bill('b', DateTime(2026, 4, 5), 10001, kind: PurchaseKind.creditNote),
    ]);
    await _rule(r, [('site', 'quai', 1)]);
    final march = await _months(r, '2026-03', '2026-03');
    expect(_received(march), 'o-1 3334 o-2 3333 o-3 3333');
    expect((march.directMinor, march.sharedMinor, march.unallocatedMinor), (0, 10000, 0), reason: 'three places share it');
    expect(_received(await _months(r, '2026-04', '2026-04')), 'o-1 -3334 o-2 -3334 o-3 -3333');
    expect(_received(await _months(r, '2026-03', '2026-04')), 'o-1 0 o-2 -1 o-3 0');
  });

  test('an office weighed by itself and by its site is one place with the sum', () async {
    final r = _repo([_bill('a', DateTime(2026, 3, 5), 10000)]);
    await _rule(r, [('site', 'quai', 3), ('office', 'o-2', 1)]);
    expect(_received(await _months(r, '2026-03', '2026-03')), 'o-1 2500 o-2 5000 o-3 2500');
  });

  test('a site without an office keeps its part, with its rule; a floor without a site counts for the default site', () async {
    final r = _repo([_bill('a', DateTime(2026, 3, 5), 3000)]);
    await _rule(r, [('site', 'vide', 1), ('site', 'main', 2)]);
    final k = await _months(r, '2026-03', '2026-03');
    expect(_received(k), 'o-9 2000');
    expect([for (final s in k.sites) '${s.name} ${s.placedMinor} ${s.resourcesMinor}'], ['Main 0 2000', 'Vide 1000 0']);
    expect(k.placedMinor, 0, reason: 'only what a line names itself');
    final lines = await r.lines(_ws, fromMonth: '2026-03', toMonth: '2026-03', resourceKind: 'site', resourceId: 'vide');
    expect([for (final l in lines.lines) (l.outcome, l.basis, l.shareMinor)], [(AllocationOutcome.rule, 'By site', 1000)]);
  });

  test('a floor that moves leaves the costs of the days before where they were', () async {
    final floors = FakeFloorPlanRepository()..siteToday = () => DateTime(2026, 12, 19);
    final r = _repo([_bill('a', DateTime(2026, 3, 5), 9000), _bill('b', DateTime(2026, 7, 5), 9000)], floors: floors);
    await _rule(r, [('site', 'quai', 1), ('site', 'vide', 1)]);
    String sites(CostAllocationKpi k) => [for (final s in k.sites) '${s.name} ${(s.placedMinor ?? 0) + (s.resourcesMinor ?? 0)}'].join(', ');
    final march = await _months(r, '2026-03', '2026-03');
    await floors.setLevelSite('ground', 'vide', from: DateTime(2026, 6, 15));
    expect(sites(await _months(r, '2026-03', '2026-03')), sites(march));
    expect(_received(await _months(r, '2026-03', '2026-03')), _received(march));
    expect(_received(await _months(r, '2026-07', '2026-07')), 'o-1 1500 o-2 1500 o-3 1500', reason: 'the floor stands at the other site');
    final lines = await r.lines(_ws, fromMonth: '2026-03', toMonth: '2026-07', resourceKind: 'site', resourceId: 'vide');
    expect({for (final l in lines.lines) l.dated.month}, {3, 7});
    expect([for (final l in lines.lines) if (l.dated.month == 3) l.shareMinor], [4500], reason: 'its own part, no office was there');
  });

  test('a site nobody knows is refused', () {
    expect(_rule(_repo(const []), [('site', 'elsewhere', 1)]), throwsA(anything));
  });

  test('what spreads the rent is read from its newest bill', () async {
    final r = _repo([_bill('a', DateTime(2026, 3, 5), 3000), _bill('b', DateTime(2026, 4, 5), 3000)]);
    expect((await r.rentSpread(_ws, 'lease-2')).state, RentSpreadState.noBill);
    expect((await r.rentSpread(_ws, 'lease-1')).state, RentSpreadState.none);
    final rule = await _rule(r, [('site', 'quai', 1)]);
    final spread = await r.rentSpread(_ws, 'lease-1');
    expect((spread.state, spread.ruleId, spread.basis, spread.billedOn), (RentSpreadState.rule, rule.ruleId, 'By site', DateTime(2026, 4, 5)));
    await _rule(r, [('office', 'o-1', 1)], request: 'two');
    expect((await r.rentSpread(_ws, 'lease-1')).state, RentSpreadState.conflict);
  });

  test('the lease of Atelier du Marché says what is true of its rent', () async {
    final spread = await DemoFixture.build().stores.at(DemoSpaceKey.home).allocation.rentSpread(demoFirstSpaceId, 'demo-lease-premises');
    expect(spread.state, RentSpreadState.none);
    expect(spread.billedOn, isNotNull);
  });
}
