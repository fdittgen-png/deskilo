// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a lease covers, without a screen: the first periods that are paid, what a save sends and an answer gives, why a place
// is refused, and that the Demo refuses what the server refuses.
import 'package:deskilo/core/demo/data/premises_lease_repository.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/features/money/application/lease_place_refused.dart';
import 'package:deskilo/features/money/domain/lease_places.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:flutter_test/flutter_test.dart';

/// A house with a floor, two rooms on it and a table in the first.
final _plan = PlanPlaces(const [
  PlanPlace(kind: PlaceKind.site, id: 'house', name: 'House', path: 'House'),
  PlanPlace(kind: PlaceKind.level, id: 'floor', name: 'Floor', path: 'Floor', parent: (kind: 'site', id: 'house')),
  PlanPlace(kind: PlaceKind.office, id: 'studio', name: 'Studio', path: 'Floor › Studio', parent: (kind: 'level', id: 'floor')),
  PlanPlace(kind: PlaceKind.desk, id: 'table', name: 'Table', path: 'Floor › Studio › Table', parent: (kind: 'office', id: 'studio')),
  PlanPlace(kind: PlaceKind.office, id: 'shared', name: 'Shared', path: 'Floor › Shared', parent: (kind: 'level', id: 'floor')),
]);

final _starts = DateTime(2031);

/// An entry of the places of a lease.
LeasePlace _at(String kind, String id, {DateTime? from, DateTime? to}) => LeasePlace(kind: kind, id: id, from: from, to: to);

/// What is saved of a lease of [premises] that covers [places].
LeaseDraft _draft(String premises, List<LeasePlace>? places, {PremisesLease? on, ({int? cents, int? everyMonths})? first}) => LeaseDraft(
  leaseId: on?.id,
  revision: on?.revision ?? 0,
  supplierId: 's',
  premises: premises,
  startsOn: _starts,
  places: places,
  first: first,
  requestId: '$premises ${on?.revision} ${places?.map((p) => p.toPayload())} $first',
);

/// The first rent of [lease], which makes it active.
LeaseTermCommand _rent(PremisesLease lease) => LeaseTermCommand(
  leaseId: lease.id,
  revision: lease.revision,
  kind: LeaseTermKind.rent,
  amountCents: 1000,
  effectiveFrom: lease.startsOn,
  requestId: 'rent ${lease.id} ${lease.revision}',
);

/// Why [save] is refused; null when it is not.
Future<LeasePlaceRefusal?> _why(Future<PremisesLease> save) async {
  try {
    await save;
    return null;
  } on Object catch (e) {
    return leasePlaceRefused(e);
  }
}

void main() {
  FakePremisesLeaseRepository repo() => FakePremisesLeaseRepository()..plan = () => _plan;
  List<String> days(DateTime start, int every) => [
    for (final p in firstLeasePeriods(start, every)) '${p.from.month}/${p.from.day}-${p.to.month}/${p.to.day}',
  ];

  test('the first periods follow each other for 1, 3, 6 and 12 months', () {
    expect(days(DateTime(2027, 1, 15), 1), ['1/15-2/14', '2/15-3/14', '3/15-4/14']);
    expect(days(DateTime(2027), 3), ['1/1-3/31', '4/1-6/30', '7/1-9/30']);
    expect(days(DateTime(2027, 7), 6), ['7/1-12/31', '1/1-6/30', '7/1-12/31']);
    expect(days(DateTime(2027, 3, 10), 12), ['3/10-3/9', '3/10-3/9', '3/10-3/9']);
    expect([for (final p in firstLeasePeriods(DateTime(2027, 3, 10), 12)) p.to.year], [2028, 2029, 2030]);
  });

  test('a lease from the 31st is paid on the last day of a shorter month, and on the 31st again after it', () {
    expect(days(DateTime(2027, 1, 31), 1), ['1/31-2/27', '2/28-3/30', '3/31-4/29']);
    expect(days(DateTime(2027, 8, 31), 6), ['8/31-2/28', '2/29-8/30', '8/31-2/27']);
    expect(days(DateTime(2028, 2, 29), 12), ['2/29-2/27', '2/28-2/27', '2/28-2/27']);
  });

  test('a save sends the places and the first amount, and leaves out what it does not name', () {
    final sent = _draft('A', [_at('office', 'studio', from: _starts, to: DateTime(2031, 3))], first: (cents: 5000, everyMonths: 3)).toPayload();
    expect(sent['places'], [
      {'kind': 'office', 'id': 'studio', 'from': '2031-01-01', 'to': '2031-03-01'},
    ]);
    expect((sent['first_amount_cents'], sent['first_every_months']), (5000, 3));
    final amended = _draft('A', null).toPayload();
    expect(amended.keys, isNot(anyOf(contains('places'), contains('first_amount_cents'), contains('first_every_months'))));
  });

  test('an answer gives the places, one that is gone without a name, and an old answer none', () {
    final json = {'id': 'l', 'revision': 1, 'supplier_id': 's', 'starts_on': '2031-01-01', 'terms': const <Object?>[], 'settlements': const <Object?>[]};
    final lease = PremisesLease.fromJson({
      ...json,
      'first_amount_cents': 5000,
      'first_every_months': 6,
      'places': [
        {'kind': 'office', 'id': 'studio', 'name': 'Studio', 'path': ['House', 'Floor', 'Studio'], 'from': '2031-01-01', 'to': null},
        {'kind': 'desk', 'id': 'old', 'name': null, 'path': const <Object?>[], 'from': '2031-01-01', 'to': '2031-02-01'},
      ],
    });
    expect((lease.firstAmountCents, lease.firstEveryMonths), (5000, 6));
    expect([for (final p in lease.places) (p.pathText, p.gone, p.to)], [
      ('House › Floor › Studio', false, null),
      ('', true, DateTime(2031, 2)),
    ]);
    expect(PremisesLease.fromJson(json).places, isEmpty);
  });

  test('the Demo refuses a place as the server does, with the names', () async {
    final leases = repo();
    Future<LeasePlaceRefusal?> why(List<LeasePlace> places) => _why(leases.saveLease('ws', _draft('New', places)));
    final partOf = await why([_at('desk', 'table'), _at('level', 'floor')]);
    expect((partOf?.problem, partOf?.name, partOf?.other), (LeasePlaceProblem.partOf, 'Table', 'Floor'));
    expect((await why([_at('office', 'studio'), _at('office', 'studio')]))?.problem, LeasePlaceProblem.twice);
    expect((await why([_at('office', 'none')]))?.problem, LeasePlaceProblem.unknown);
    final early = await why([_at('office', 'studio', from: DateTime(2030))]);
    expect((early?.problem, early?.name, early?.from), (LeasePlaceProblem.beforeStart, 'Studio', _starts));
    expect((await why([_at('office', 'studio', to: DateTime(2030))]))?.problem, LeasePlaceProblem.beforeFrom);
    expect(leases.leases, isEmpty, reason: 'no refusal leaves a lease');
  });

  test('a draft blocks nobody; a running lease holds its places until they leave it', () async {
    final leases = repo();
    final one = await leases.saveLease('ws', _draft('One', [_at('office', 'studio')], first: (cents: 1000, everyMonths: 1)));
    final two = await leases.saveLease('ws', _draft('Two', [_at('level', 'floor')]));
    expect(one.places.single.path, ['House', 'Floor', 'Studio']);
    final running = await leases.addTerm('ws', _rent(one));
    expect((running.status, running.firstAmountCents), (LeaseStatus.active, null));
    final covered = await _why(leases.addTerm('ws', _rent(two)));
    expect((covered?.problem, covered?.name, covered?.other, covered?.lease, covered?.from, covered?.to),
        (LeasePlaceProblem.covered, 'Floor', 'Studio', 'One', _starts, null));
    await leases.saveLease('ws', _draft('One', [_at('office', 'studio', to: DateTime(2031, 1, 31))], on: running));
    final after = await leases.saveLease('ws', _draft('Two', [_at('office', 'studio', from: DateTime(2031, 2))], on: two));
    expect((await leases.addTerm('ws', _rent(after))).status, LeaseStatus.active);
  });

  test('a place added to a running lease follows the last day of the one it takes the turn of', () {
    final today = DateTime(2031, 5, 31);
    List<DateTime?> begins(DateTime? roomLeaves) => [
      for (final p in leasePlacesInTurn(
        [_at('office', 'studio', from: _starts, to: roomLeaves), _at('level', 'floor'), _at('desk', 'other')],
        earliest: today,
        had: (p) => p.id == 'studio',
        related: (a, b) => {a.id, b.id}.containsAll({'studio', 'floor'}),
      ))
        p.from,
    ];
    expect(begins(today), [_starts, DateTime(2031, 6), today]);
    expect(begins(DateTime(2031, 8, 15)), [_starts, DateTime(2031, 8, 16), today]);
    expect(begins(DateTime(2031, 2)), [_starts, today, today], reason: 'it left long ago');
  });
}
