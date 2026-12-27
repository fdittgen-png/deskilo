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
  final floors = [for (final level in levels) (level: level, plan: space.floorPlan.planOf(level.id))];
  return planPlacesOf(
    sites: space.workspaces.sitesOf(key.id),
    levels: levels,
    places: placesOfFloors(floors),
    meetingRooms: meetingRoomsOf(floors),
  );
}
