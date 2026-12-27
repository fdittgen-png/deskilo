// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business can rent out: its whole sites, its floors, and their offices, tables and seats, each with whether it has a
// price.
import '../../../core/places/plan_places.dart';
import '../../money/domain/space_rental.dart';

/// A place of the plan: its name, where it sits, and the place it may take its prices from.
typedef RentablePlace = ({RentalPlace place, String name, String path, ({RentalPlace place, String name})? parent});

/// A site with its floors, by their id and name in the plan's order: rented whole, floor by floor in one booking.
typedef RentalSite = ({String id, String name, Map<String, String> floors});

/// What the form that rents a place out offers.
class RentOutPlaces {
  const RentOutPlaces._({required this.plan, required this.sites, required this.places, required this.priced});

  /// The [sites] and [places] of the [plan] with their prices read from the rate-card [lines]; [fallbacks] are the ids of the
  /// places that take their parent's prices while they have none.
  factory RentOutPlaces.of({
    required PlanPlaces plan,
    required List<RentalSite> sites,
    required List<RentablePlace> places,
    required List<PriceRuleLine> lines,
    required Set<String> fallbacks,
  }) {
    final own = {
      for (final l in lines)
        if (l.practitionerId == null) l.place.id,
    };
    final priced = <String>{};
    // a parent stands before what belongs to it, so its answer is known here
    for (final p in places) {
      final byParent = fallbacks.contains(p.place.id) && priced.contains(p.parent?.place.id);
      if (own.contains(p.place.id) || byParent) priced.add(p.place.id);
    }
    return RentOutPlaces._(plan: plan, sites: sites, places: places, priced: priced);
  }

  /// The same places as the tree they are chosen from shows them.
  final PlanPlaces plan;

  /// The sites that can be rented whole; none where the server books no whole site.
  final List<RentalSite> sites;

  /// Every place, each floor followed by what stands on it.
  final List<RentablePlace> places;

  /// The ids of the places that have a price, their own or the one of the place they belong to.
  final Set<String> priced;

  /// Whether every floor of [site] has a price: only then does the whole site have one.
  bool sitePriced(RentalSite site) => priced.containsAll(site.floors.keys);

  /// The site [place] is where it can be rented whole, or null.
  RentalSite? siteAt(PlanPlace place) =>
      place.kind == PlaceKind.site ? sites.where((s) => s.id == place.id).firstOrNull : null;

  /// Whether [place], a site or anything on it, has a price.
  bool hasPrice(PlanPlace place) => switch (siteAt(place)) {
    final site? => sitePriced(site),
    null => priced.contains(place.id),
  };
}
