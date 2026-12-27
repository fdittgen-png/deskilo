// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app gives every field that chooses a place: the sites with their floors, rooms, tables and seats, out of the one
// read of the plan, and a failed read that is asked again.
import 'package:deskilo/app/space_rental/rentable_places.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/features/plan/domain/desk.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart' hide levels;
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1';
const _harbour = Site(id: 's1', workspaceId: _ws, name: 'Harbour', isDefault: true);
const _mill = Site(id: 's2', workspaceId: _ws, name: 'Mill');

/// Counts how often each floor's plan is asked for, and fails the first time when told to.
class _Plans extends FakeFloorPlanRepository {
  _Plans({this.failOnce = false}) {
    levels.addAll(const [
      Level(id: 'l1', workspaceId: _ws, name: 'Ground floor', sortOrder: 0),
      Level(id: 'l2', workspaceId: _ws, name: 'Loft', sortOrder: 1, siteId: 's2'),
    ]);
    offices.add(
      const Office(
        id: 'o1', workspaceId: _ws, levelId: 'l1', name: 'Studio', color: 0, bookableAsWhole: true,
        rect: GridRect(x: 0, y: 0, w: 1, h: 1),
      ),
    );
  }

  bool failOnce;
  final asked = <String>[];

  @override
  Future<FloorPlan> fetchPlan(String levelId) {
    asked.add(levelId);
    if (failOnce) {
      failOnce = false;
      throw StateError('no answer');
    }
    return super.fetchPlan(levelId);
  }
}

/// The app over [plans] and [sites].
ProviderContainer _app(_Plans plans, List<Site> sites) {
  final c = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      planPlacesFromApp,
      floorPlanRepositoryProvider.overrideWithValue(plans),
      levelsProvider.overrideWith((ref) async => plans.levels),
      sitesProvider.overrideWith((ref) async => sites),
    ],
  );
  addTearDown(c.dispose);
  c.listen(planPlacesProvider, (_, _) {}, onError: (_, _) {});
  return c;
}

/// The names in [plan], each with the place it is part of.
List<String> _names(PlanPlaces plan) => [for (final p in plan.all) '${p.name} in ${plan[p.parent]?.name}'];

void main() {
  test('each floor is under its site, one without a site under the default one', () async {
    final plan = await _app(_Plans(), const [_harbour, _mill]).read(planPlacesProvider.future);
    expect(_names(plan), [
      'Harbour in null', 'Mill in null', 'Ground floor in Harbour', 'Studio in Ground floor', 'Loft in Mill',
    ]);
    expect(plan.fullPath(plan[(kind: 'office', id: 'o1')]!), 'Harbour › Ground floor › Studio');
  });

  test('a business without sites has its floors at the top', () async {
    final plan = await _app(_Plans(), const []).read(planPlacesProvider.future);
    expect([for (final p in plan.inside(null)) p.name], ['Ground floor', 'Loft']);
  });

  test('the plan is read once for the places to choose and the places with a price', () async {
    final plans = _Plans();
    final c = _app(plans, const [_harbour])..listen(rentablePlacesProvider, (_, _) {});
    await c.read(planPlacesProvider.future);
    await c.read(rentablePlacesProvider.future);
    expect(plans.asked, ['l1', 'l2']);
  });

  test('a seat that is a meeting room is known as one, and the plan is read once', () async {
    final plans = _Plans()
      ..desks.add(const Desk(id: 'd1', workspaceId: _ws, officeId: 'o1', name: 'Table', rect: GridRect(x: 0, y: 0, w: 1, h: 1)))
      ..seats.addAll(const [
        Seat(
          id: 'chair', workspaceId: _ws, deskId: 'd1', name: 'Chair', x: 0, y: 0, orientation: SeatOrientation.n, chair: '',
          amenities: [],
        ),
        Seat(
          id: 'blue', workspaceId: _ws, deskId: 'd1', name: 'Blue room', x: 1, y: 0, orientation: SeatOrientation.n, chair: '',
          amenities: [], resourceKind: ResourceKind.room, capacity: 6,
        ),
      ]);
    final plan = await _app(plans, const [_harbour]).read(planPlacesProvider.future);
    expect([for (final p in plan.all) if (p.isMeetingRoom) p.id], ['blue']);
    expect(plans.asked, ['l1', 'l2']);
  });

  test('a failed read is a failure, and Try again asks the server again', () async {
    final plans = _Plans(failOnce: true);
    final c = _app(plans, const [_harbour]);
    await expectLater(c.read(planPlacesProvider.future), throwsStateError);
    c.invalidate(planPlacesProvider);
    final plan = await c.read(planPlacesProvider.future);
    expect(plan.all, hasLength(4));
    expect(plans.asked, ['l1', 'l2', 'l1'], reason: 'only what failed is asked for again');
  });

  test('without the app the places are a failed read, never an empty plan', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.listen(planPlacesProvider, (_, _) {}, onError: (_, _) {});
    await expectLater(c.read(planPlacesProvider.future), throwsA(anything));
  });
}
