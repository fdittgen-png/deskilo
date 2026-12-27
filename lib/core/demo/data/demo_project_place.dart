// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the building of a Demo project stands, kept by the rules of the server.
import '../../country/postal_geography.dart';

import 'demo_project_team.dart' show demoProjectRefused;

/// A project as the Demo keeps it.
typedef DemoPlaceRow = Map<String, Object?>;

/// The facts about the building of a project nobody chose yet.
const DemoPlaceRow demoNoPlace = {'place_country': null, 'place_vat_reviewed': null};

/// Refuses the country in [data] where the project [kept] is no work on a building, and a word that is no country.
void demoCheckProjectPlace(DemoPlaceRow? kept, DemoPlaceRow data) {
  final country = '${data['place_country'] ?? ''}'.trim().toUpperCase();
  if (country.isEmpty) return;
  final supply = data.containsKey('supply') ? data['supply'] : kept?['supply'];
  if (supply != 'property') throw demoProjectRefused('place_country', 'unexpected');
  if (!PostalGeography.countries.any((c) => c.code == country)) throw demoProjectRefused('place_country', 'unknown');
}

/// What [data] changes of the building of the project [kept] beyond its own words: another country, customer or kind of
/// service is judged anew, so a word about the VAT that came with none for it goes.
DemoPlaceRow demoPlaceJudgedAnew(DemoPlaceRow kept, DemoPlaceRow data) => {
  if (!data.containsKey('place_vat_reviewed') &&
      const ['place_country', 'customer', 'supply'].any((k) => data.containsKey(k) && data[k] != kept[k]))
    'place_vat_reviewed': null,
};
