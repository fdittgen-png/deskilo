// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan of the business as the one choice of places shows it: its sites above the floors, rooms, tables and seats the
// app has read already.
import '../core/places/plan_places.dart';
import '../features/plan/domain/level.dart';
import '../features/reservations/domain/rent_out_places.dart' show RentablePlace;
import '../features/workspace/domain/site.dart';

/// The [sites] with the [places] under them, each floor under the site [levels] names for it. A floor without a site
/// belongs to the default one, and stands alone in a business without sites.
PlanPlaces planPlacesOf({
  required List<Site> sites,
  required List<Level> levels,
  required List<RentablePlace> places,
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
        parent: switch ((p.parent, siteOf[p.place.id])) {
          (final up?, _) => (kind: up.place.kind.name, id: up.place.id),
          (null, final site?) => (kind: PlaceKind.site.name, id: site.id),
          _ => null,
        },
      ),
  ]);
}
