// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A plan to choose places from, for the tests of the part and of the forms that use it.
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

const PlaceRef harbour = (kind: 'site', id: 's-harbour');
const PlaceRef groundFloor = (kind: 'level', id: 'l-ground');
const PlaceRef firstFloor = (kind: 'level', id: 'l-first');
const PlaceRef studio = (kind: 'office', id: 'o-studio');
const PlaceRef lumiere = (kind: 'office', id: 'o-lumiere');
const PlaceRef bigTable = (kind: 'desk', id: 'd-big');
const PlaceRef seat1 = (kind: 'seat', id: 'st-1');

const _harbour = [
  PlanPlace(kind: PlaceKind.site, id: 's-harbour', name: 'Harbour', path: 'Harbour'),
  PlanPlace(kind: PlaceKind.level, id: 'l-ground', name: 'Ground floor', path: 'Ground floor', parent: harbour),
  PlanPlace(kind: PlaceKind.office, id: 'o-studio', name: 'Studio', path: 'Ground floor › Studio', parent: groundFloor),
  PlanPlace(
    kind: PlaceKind.desk, id: 'd-big', name: 'Big table', path: 'Ground floor › Studio › Big table', parent: studio),
  PlanPlace(
    kind: PlaceKind.seat, id: 'st-1', name: 'Seat 1', path: 'Ground floor › Studio › Big table › Seat 1',
    parent: bigTable),
  PlanPlace(
    kind: PlaceKind.office, id: 'o-lumiere', name: 'Salle Lumière', path: 'Ground floor › Salle Lumière',
    parent: groundFloor),
  PlanPlace(kind: PlaceKind.level, id: 'l-first', name: 'First floor', path: 'First floor', parent: harbour),
];

/// One site of two floors, with a room, a table and a seat on the first of them.
final oneSite = PlanPlaces(_harbour);

/// The same business with a second site, whose floor has the name of a floor of the first.
final twoSites = PlanPlaces(const [
  ..._harbour,
  PlanPlace(kind: PlaceKind.site, id: 's-mill', name: 'Mill', path: 'Mill'),
  PlanPlace(
    kind: PlaceKind.level, id: 'l-mill', name: 'Ground floor', path: 'Ground floor', parent: (kind: 'site', id: 's-mill')),
  PlanPlace(
    kind: PlaceKind.office, id: 'o-shop', name: 'Workshop', path: 'Ground floor › Workshop',
    parent: (kind: 'level', id: 'l-mill')),
]);

/// Gives the forms of a test the places of [plan]; a business without a plan when none is named.
Override planPlacesOfTest([PlanPlaces? plan]) => planPlacesProvider.overrideWith((ref) async => plan ?? PlanPlaces(const []));

/// A plan of the test's own: each place by its kind, id and name, and the place it is part of, which stands before it.
PlanPlaces planOf(List<(PlaceKind kind, String id, String name, PlaceRef? parent)> places) {
  final paths = <PlaceRef, String>{};
  return PlanPlaces([
    for (final (kind, id, name, parent) in places)
      PlanPlace(
        kind: kind,
        id: id,
        name: name,
        path: paths[(kind: kind.name, id: id)] = switch (parent) {
          (kind: 'site', id: _) || null => name,
          final up => '${paths[up]}${PlanPlaces.pathMark}$name',
        },
        parent: parent,
      ),
  ]);
}
