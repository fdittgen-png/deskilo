// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan of a Demo space as the app shows it to a field that chooses a place, read without waiting: a rule of the Demo
// that asks what a room is part of sees what a visitor added, renamed or took away.
import '../../app/plan_places.dart';
import '../places/plan_places.dart';
import 'demo_spaces.dart';

/// The sites, floors, rooms, tables and seats the space [key] has now, out of its own stores [space].
PlanPlaces demoPlanPlaces(DemoSpaceParts space, DemoSpaceKey key) {
  final levels = space.floorPlan.levelsOf(key.id);
  return planPlacesOf(
    sites: space.workspaces.sitesOf(key.id),
    levels: levels,
    places: placesOfFloors([for (final level in levels) (level: level, plan: space.floorPlan.planOf(level.id))]),
  );
}

/// One booking as a lease tells it: its place and its time, not whose it is.
typedef DemoBookedOn = ({String place, DateTime startsAt, DateTime endsAt});

/// What is booked on, in or around some places between two moments; without the last one, from the first one on.
typedef DemoBookingsOn = List<DemoBookedOn> Function(List<PlaceRef> places, DateTime from, DateTime? to);

/// The bookings of [space] that take one of [places] along: on it, in it, or on what it is part of.
List<DemoBookedOn> demoBookingsOn(
  DemoSpaceParts space,
  DemoSpaceKey key,
  List<PlaceRef> places,
  DateTime from,
  DateTime? to,
) {
  final plan = demoPlanPlaces(space, key);
  bool within(PlanPlace place, PlaceRef ref) => place.ref == ref || plan.above(place).any((up) => up.ref == ref);
  bool meets(PlanPlace place, PlaceRef ref) {
    final other = plan[ref];
    return within(place, ref) || (other != null && within(other, place.ref));
  }
  final found = <DemoBookedOn>[];
  for (final b in space.reservations.reservations) {
    if (!b.isActive || !b.endsAt.isAfter(from) || (to != null && !b.startsAt.isBefore(to))) continue;
    final at = [
      (PlaceKind.seat, b.seatId),
      (PlaceKind.desk, b.deskId),
      (PlaceKind.office, b.officeId),
      (PlaceKind.level, b.levelId),
    ].where((t) => t.$2 != null).firstOrNull;
    final target = at == null ? null : plan[(kind: at.$1.name, id: at.$2!)];
    if (target == null || !places.any((ref) => meets(target, ref))) continue;
    found.add((place: target.name, startsAt: b.startsAt, endsAt: b.endsAt));
  }
  return found;
}
