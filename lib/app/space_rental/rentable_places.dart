// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What may have a rate card: every level of the business with its offices, tables and seats, and the rooms practitioners
// hire. Read by the page of the rate cards, by a room's own card and by the form that rents a place out, so all name a
// place and its prices alike.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/data/read_to_end.dart';
import '../../core/places/plan_places_provider.dart';
import '../../core/state/read_again.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../features/plan/domain/floor_plan.dart';
import '../../features/plan/domain/level.dart';
import '../../features/plan/domain/office.dart' show AreaKind;
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/reservations/domain/rent_out_places.dart';
import '../../features/reservations/providers/rent_out_places_provider.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/domain/site.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../plan_places.dart';
import 'rate_card_access.dart';

export '../../features/reservations/domain/rent_out_places.dart' show RentablePlace;

/// The rooms practitioners hire, and the practitioners who may have a price of their own.
typedef HiredRooms = ({List<RentablePlace> rooms, List<({String id, String name})> practitioners});

const HiredRooms _noRooms = (rooms: [], practitioners: []);

/// The studio's rooms in use, for whoever prices them (the server asks the same: the services and the finances); none while
/// rooms are not hired out.
final hiredRoomsProvider = FutureProvider.autoDispose.family<HiredRooms, String>((ref, workspaceId) async {
  if (!pricesHiredRooms(ref.watch(enabledFeaturesSyncProvider).contains, ref.watch(myPermissionsProvider))) return _noRooms;
  final roomsRead = ref.watch(sessionRoomsProvider(workspaceId).future);
  final practitionersRead = ref.watch(sessionPractitionersProvider(workspaceId).future);
  final placesRead = ref.watch(rentablePlacesProvider.future);
  final rooms = await roomsRead;
  final practitioners = await practitionersRead;
  final places = {for (final p in await placesRead) p.place.id: p};
  return (
    rooms: [
      for (final r in rooms)
        if (!r.retired)
          (
            place: (kind: RentalPlaceKind.sessionRoom, id: r.id),
            name: r.name,
            path: r.name,
            parent: switch (places[r.place?.id]) {
              final at? => (place: at.place, name: at.path),
              null => null,
            },
          ),
    ],
    practitioners: [
      for (final p in practitioners)
        if (!p.retired) (id: p.id, name: p.displayName),
    ],
  );
}, name: 'hiredRoomsProvider');

/// Each floor with its plan, in the order of the floors; held until the plans of the floors are asked for. What could not be
/// read the last time is asked for again.
Future<List<({Level level, FloorPlan plan})>> _floors(Ref ref) => readToEnd(ref, () async {
  readAgainIfFailed(ref, levelsProvider);
  final levels = await ref.watch(levelsProvider.future);
  for (final level in levels) {
    readAgainIfFailed(ref, floorPlanProvider(level.id));
  }
  final plans = await Future.wait([for (final level in levels) ref.watch(floorPlanProvider(level.id).future)]);
  return [for (final (i, plan) in plans.indexed) (level: levels[i], plan: plan)];
});

/// Every level of the business, its offices, their tables and their seats, in the plan's order.
final rentablePlacesProvider = FutureProvider.autoDispose<List<RentablePlace>>((ref) async {
  final out = <RentablePlace>[];
  for (final (:level, :plan) in await _floors(ref)) {
    final levelPlace = (kind: RentalPlaceKind.level, id: level.id);
    out.add((place: levelPlace, name: level.name, path: level.name, parent: null));
    for (final office in plan.offices) {
      final officePlace = (kind: RentalPlaceKind.office, id: office.id);
      final officePath = '${level.name} › ${office.name}';
      out.add((place: officePlace, name: office.name, path: officePath, parent: (place: levelPlace, name: level.name)));
      for (final desk in plan.desksOf(office.id)) {
        final deskPlace = (kind: RentalPlaceKind.desk, id: desk.id);
        final deskPath = '$officePath › ${desk.name}';
        out.add((place: deskPlace, name: desk.name, path: deskPath, parent: (place: officePlace, name: office.name)));
        for (final seat in plan.seatsOf(desk.id)) {
          out.add((
            place: (kind: RentalPlaceKind.seat, id: seat.id),
            name: seat.name,
            path: '$deskPath › ${seat.name}',
            parent: (place: deskPlace, name: desk.name),
          ));
        }
      }
    }
  }
  return out;
}, name: 'rentablePlacesProvider');

/// The ids of the areas that are for parking.
final parkingAreasProvider = FutureProvider.autoDispose<Set<String>>((ref) async => {
  for (final floor in await _floors(ref))
    for (final office in floor.plan.offices)
      if (office.areaKind == AreaKind.parking) office.id,
}, name: 'parkingAreasProvider');

/// The sites, the floors and what stands on them, as the choice of places and the form that rents one out both take them: one
/// read of the plan, asked for before anything is waited for. The first failure is the one said.
Future<({List<Site> sites, List<Level> levels, List<RentablePlace> places})> _planParts(Ref ref) async {
  readAgainIfFailed(ref, sitesProvider);
  readAgainIfFailed(ref, rentablePlacesProvider);
  final reads = (
    ref.watch(sitesProvider.future),
    ref.watch(levelsProvider.future),
    ref.watch(rentablePlacesProvider.future),
  );
  await Future.wait<Object?>([reads.$1, reads.$2, reads.$3]);
  return (sites: await reads.$1, levels: await reads.$2, places: await reads.$3);
}

/// Gives every field that chooses a place the plan of the business.
final Override planPlacesFromApp = planPlacesProvider.overrideWith((ref) async {
  final plan = await _planParts(ref);
  return planPlacesOf(sites: plan.sites, levels: plan.levels, places: plan.places);
});

/// Gives the form that rents a place out what the business can rent: its whole sites and its places, and what has a price.
final Override rentOutPlacesFromApp = rentOutPlacesProvider.overrideWith((ref, workspaceId) async {
  final wholeSites = ref.watch(spaceRentalRepositoryProvider) is SiteRentalRepository;
  final reads = (
    _planParts(ref),
    ref.watch(spaceRentalLinesProvider(workspaceId).future),
    ref.watch(spaceRentalFallbacksProvider(workspaceId).future),
  );
  // waited for together: the first failure is the one said
  await Future.wait<Object?>([reads.$1, reads.$2, reads.$3]);
  final (:sites, :levels, :places) = await reads.$1;
  return RentOutPlaces.of(
    plan: planPlacesOf(sites: sites, levels: levels, places: places),
    places: places,
    lines: await reads.$2,
    fallbacks: await reads.$3,
    sites: [
      if (wholeSites)
        for (final site in sites)
          // a floor without a site belongs to the default one
          if ({
            for (final level in levels)
              if (level.siteId == site.id || (level.siteId == null && site.isDefault)) level.id: level.name,
          } case final floors when floors.isNotEmpty)
            (id: site.id, name: site.name, floors: floors),
    ],
  );
});
