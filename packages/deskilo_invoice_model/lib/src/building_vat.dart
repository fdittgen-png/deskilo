// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'place_of_supply.dart';
import 'vat_treatment.dart';

/// What an invoice still has to be told about work on a building abroad. [wire] ends the word the server refuses with:
/// `line_<n>_place_vat`.
enum BuildingVatAsk {
  /// The place is no country.
  country('place_country'),

  /// Nobody has said yet that the customer owes the VAT in the country of the building.
  review('place_vat'),

  /// The customer is no business, so the seller would have to register for VAT there, which this app does not do.
  buyer('place_vat_buyer');

  const BuildingVatAsk(this.wire);

  /// The word of the server for it.
  final String wire;
}

/// The answer of [buildingVat]: the VAT category of the line, or what is still to be said. With neither the line is judged by
/// [supplyVatCategory], as one at home is.
typedef BuildingVat = ({String category, BuildingVatAsk? ask});

/// Where the building stands: the country as it was said, whether that is a country at all, and whether the business has said that the
/// customer owes the VAT there.
typedef BuildingPlace = ({String country, bool known, bool reviewed});

/// The VAT of work on a building that stands at [place], the twin of `public.building_vat_category`.
///
/// Such work is taxed where the building stands (Directive 2006/112/EC art. 47), so abroad the seller's own VAT is never the answer by
/// itself. The business says that the customer owes the VAT there; then a business is invoiced without VAT. Reverse charge, export
/// or exempt, set on the customer by hand, and a seller without VAT are asked nothing.
BuildingVat buildingVat({
  required VatTreatment treatment,
  required bool sellerVatRegistered,
  required String sellerCountry,
  required BuildingPlace place,
  required String buyerCapacity,
  required TaxReferenceSet reference,
}) {
  const asBefore = (category: '', ask: null);
  // domestic speaks of the sales at home: it is no word about the VAT of another country
  final judged = treatment == VatTreatment.auto || treatment == VatTreatment.domestic;
  if (!judged || !sellerVatRegistered) return asBefore;
  final country = euCountryCode(place.country, reference: reference);
  if (country.isEmpty || country == euCountryCode(sellerCountry, reference: reference)) return asBefore;
  if (!place.known) return (category: '', ask: BuildingVatAsk.country);
  if (!place.reviewed) return (category: '', ask: BuildingVatAsk.review);
  if (buyerCapacity != 'business') return (category: '', ask: BuildingVatAsk.buyer);
  final inUnion = isEuCountry(sellerCountry, reference: reference) && isEuCountry(country, reference: reference);
  return (category: inUnion ? uncl5305ReverseCharge : 'G', ask: null);
}
