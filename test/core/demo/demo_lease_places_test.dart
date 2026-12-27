// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lease of the Demo names three places of the Demo's own plan, and holds them: another lease on one of them, or on the
// floor above it, is refused as the server refuses it. The plan is the one the app shows, with what a visitor changes on it.
import 'package:deskilo/app/space_rental/rentable_places.dart' show planPlacesFromApp;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/features/money/application/lease_place_refused.dart';
import 'package:deskilo/features/money/domain/lease_places.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart' hide levels;
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _space = DemoSpaceKey.home.id;

/// The plan of the space [key] as the app gives it to every field that chooses a place.
Future<PlanPlaces> _shown(DemoFixture f, DemoSpaceKey key) async {
  final space = f.space(key);
  final c = ProviderContainer(
    overrides: [
      planPlacesFromApp,
      floorPlanRepositoryProvider.overrideWithValue(space.floorPlan),
      levelsProvider.overrideWith((ref) => space.floorPlan.fetchLevels(key.id)),
      sitesProvider.overrideWith((ref) => space.workspaces.fetchSites(key.id)),
    ],
  );
  addTearDown(c.dispose);
  c.listen(planPlacesProvider, (_, _) {});
  return c.read(planPlacesProvider.future);
}

/// What stands on [plan], each with its path and what it is part of.
List<(PlaceRef, String, PlaceRef?)> _lines(PlanPlaces plan) => [for (final p in plan.all) (p.ref, p.path, p.parent)];

/// Saves a new lease of [premises] on the place [kind] [id], from the day the Demo opens on.
Future<PremisesLease> _save(DemoFixture f, String premises, String kind, String id) =>
    f.stores.home.figures.contracts.lease.saveLease(
      _space,
      LeaseDraft(
        supplierId: 'demo-supplier-landlord',
        premises: premises,
        startsOn: DateTime(f.seededAt.year, f.seededAt.month, f.seededAt.day),
        places: [LeasePlace(kind: kind, id: id)],
        requestId: '$premises $kind $id',
      ),
    );

/// Why a new lease on the place [kind] [id] is refused.
Future<LeasePlaceRefusal?> _why(DemoFixture f, String kind, String id, {String premises = 'Next door'}) async {
  try {
    await _save(f, premises, kind, id);
    return null;
  } on Object catch (e) {
    return leasePlaceRefused(e);
  }
}

void main() {
  test('the lease covers a studio, an open area and a shared room of the plan, from its start', () async {
    final f = DemoFixture.build();
    final lease = (await f.stores.home.figures.contracts.lease.fetchLeases(_space)).single;
    final plan = await _shown(f, DemoSpaceKey.home);
    expect([for (final p in lease.places) p.id], [DemoSpace.studio, DemoSpace.mainRoom, DemoSpace.meetingRoom]);
    for (final p in lease.places) {
      final at = plan[p.ref];
      expect(at?.kind, PlaceKind.office, reason: '${p.id} stands on the plan');
      expect((p.name, p.from, p.to), (at!.name, lease.startsOn, null));
      expect(p.pathText, endsWith(at.path));
    }
    expect(lease.coveredLevels, isEmpty);
  });

  test('another lease on one of its places, or on the floor above, is refused with the names', () async {
    final f = DemoFixture.build();
    for (final (kind, id, name) in [
      ('office', DemoSpace.studio, 'Studio'),
      ('level', DemoSpace.firstFloor, 'First floor'),
      ('desk', DemoSpace.teamDesk, 'Team desk'),
    ]) {
      final why = await _why(f, kind, id);
      expect((why?.problem, why?.name, why?.lease), (LeasePlaceProblem.covered, name, '4 rue de la Foire, 34120 Pézenas'));
    }
    expect((await _why(f, 'office', 'nowhere'))?.problem, LeasePlaceProblem.unknown);
    expect(f.stores.home.figures.contracts.lease.leases, hasLength(1), reason: 'no refusal leaves a lease');
  });

  test('a room added to the plan can be leased, and holds its floor then', () async {
    final f = DemoFixture.build();
    final floor = await f.floorPlan.createLevel(_space, 'Attic', 9);
    final room = await f.floorPlan.createOffice(
      workspaceId: _space,
      levelId: floor.id,
      name: 'Archive',
      color: 1,
      bookableAsWhole: false,
      rect: const GridRect(x: 0, y: 0, w: 4, h: 4),
    );
    final lease = await _save(f, 'Attic', 'office', room.id);
    expect(lease.places.single.pathText, endsWith('Attic › Archive'));
    expect(await _why(f, 'level', floor.id), isNull, reason: 'a draft blocks nobody');
    await f.stores.home.figures.contracts.lease.addTerm(
      _space,
      LeaseTermCommand(
        leaseId: lease.id,
        revision: lease.revision,
        kind: LeaseTermKind.rent,
        amountCents: 1000,
        effectiveFrom: lease.startsOn,
        requestId: 'rent of the attic',
      ),
    );
    final why = await _why(f, 'level', floor.id, premises: 'The whole attic');
    expect((why?.problem, why?.name, why?.other), (LeasePlaceProblem.covered, 'Attic', 'Archive'));
  });

  test('a place renamed on the plan has its new name in the lease, one that is gone has none', () async {
    final f = DemoFixture.build();
    final office = f.floorPlan.offices.firstWhere((o) => o.id == DemoSpace.studio);
    f.floorPlan.offices[f.floorPlan.offices.indexOf(office)] = office.copyWith(name: 'Salle Lumière');
    await f.floorPlan.deleteOffice(DemoSpace.meetingRoom);
    final lease = (await f.stores.home.figures.contracts.lease.fetchLeases(_space)).single;
    expect([for (final p in lease.places) (p.name, p.gone)], [('Salle Lumière', false), ('Main room', false), ('', true)]);
    expect(lease.revision, f.stores.home.figures.contracts.lease.leases.single.revision, reason: 'reading changes nothing');
  });

  test('in each business of the Demo the leases know the plan the app shows', () async {
    final f = DemoFixture.build();
    for (final key in [DemoSpaceKey.home, DemoSpaceKey.newYork, DemoSpaceKey.leipzig, DemoSpaceKey.practice]) {
      final known = f.stores.at(key).figures.contracts.lease.plan;
      expect(known, isNotNull, reason: key.name);
      expect(_lines(known!()), _lines(await _shown(f, key)), reason: key.name);
    }
  });
}
