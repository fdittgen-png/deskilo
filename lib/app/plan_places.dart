// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan of the business as the one choice of places shows it: its sites above the floors, rooms, tables and seats the
// app has read already.
import '../core/places/plan_places.dart';
import '../features/money/domain/space_rental.dart' show RentalPlaceKind;
import '../features/plan/domain/floor_plan.dart';
import '../features/plan/domain/level.dart';
import '../features/plan/domain/seat.dart';
import '../features/reservations/domain/rent_out_places.dart' show RentablePlace;
import '../features/workspace/domain/site.dart';

/// Every level of [floors] with its offices, their tables and their seats, in the plan's order.
List<RentablePlace> placesOfFloors(Iterable<({Level level, FloorPlan plan})> floors) {
  final out = <RentablePlace>[];
  for (final (:level, :plan) in floors) {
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
}

/// The ids of the seats of [floors] that are meeting rooms.
Set<String> meetingRoomsOf(Iterable<({Level level, FloorPlan plan})> floors) => {
  for (final floor in floors)
    for (final seat in floor.plan.seats)
      if (seat.resourceKind == ResourceKind.room) seat.id,
};

/// The [sites] with the [places] under them, each floor under the site [levels] names for it. A floor without a site
/// belongs to the default one, and stands alone in a business without sites. [meetingRooms] are the seats that are one.
PlanPlaces planPlacesOf({
  required List<Site> sites,
  required List<Level> levels,
  required List<RentablePlace> places,
  Set<String> meetingRooms = const {},
}) {
  final byDefault = sites.where((s) => s.isDefault).firstOrNull ?? sites.firstOrNull;
  final siteOf = {
    for (final level in levels)
      level.id: sites.where((s) => s.id == level.siteId).firstOrNull ?? byDefault,
  };
  return PlanPlaces([
    for (final site in sites) PlanPlace(kind: PlaceKind.site, id: site.id, name: site.name, path: site.name),
    for (final p in places)
      PlanPlace(
        kind: PlaceKind.of(p.place.kind.name),
        id: p.place.id,
        name: p.name,
        path: p.path,
        isMeetingRoom: meetingRooms.contains(p.place.id),
        parent: switch ((p.parent, siteOf[p.place.id])) {
          (final up?, _) => (kind: up.place.kind.name, id: up.place.id),
          (null, final site?) => (kind: PlaceKind.site.name, id: site.id),
          _ => null,
        },
      ),
  ]);
}
