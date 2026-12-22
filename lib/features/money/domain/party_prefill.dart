// SPDX-License-Identifier: AGPL-3.0-or-later
//
// From a registry's answer to the form of a business, a customer's or a supplier's: which field holds what and why, so
// the review step can say it.
import '../../../core/parties/party_values.dart';
import 'company_lookup.dart';

/// Why a field of the review step holds what it holds.
enum FieldProvenance {
  /// The registry returned it.
  retrieved,

  /// The registry validated it (the identifier).
  validated,

  /// The registry returned nothing for it; what is there was typed.
  notReturned,

  /// The person changed it after the lookup.
  userEdited,
}

/// The fields of a business a registry says something about.
enum PartyField { vatId, name, street, postalCode, city, country }

/// The review step's start: the business, where each field came from, and
/// the answer that made it.
class PartyPrefill {
  const PartyPrefill({required this.party, required this.provenance, required this.result});

  final PartyValues party;
  final Map<PartyField, FieldProvenance> provenance;
  final CompanyLookupResult result;
}

/// Builds the review step from an answer: a returned field replaces the
/// typed one of [base] and is marked retrieved; a field the registry did not
/// return keeps what was typed and is marked so; the identifier is marked
/// validated only when the registry said so. Nothing is invented.
PartyPrefill prefillFromLookup({
  required CompanyLookupRequest request,
  required CompanyLookupResult result,
  required CompanyLookupCapability capability,
  PartyValues base = const PartyValues(),
}) {
  final provenance = <PartyField, FieldProvenance>{};
  // the returned value of a field, or the one typed; says in the provenance which it is
  String pick(PartyField key, CompanyField field, String typed) {
    final value = result.fields[field];
    if (value != null) {
      provenance[key] = FieldProvenance.retrieved;
      return value;
    }
    if (capability.fields.contains(field)) {
      provenance[key] = FieldProvenance.notReturned;
    }
    return typed;
  }

  if (result.validation == IdentifierValidation.validated) {
    provenance[PartyField.vatId] = FieldProvenance.validated;
  }
  final typed = base.address;
  // the number names its country, so a country merely typed gives way to it
  final country = pick(PartyField.country, CompanyField.countryCode, request.countryCode);
  return PartyPrefill(
    party: PartyValues(
      name: pick(PartyField.name, CompanyField.legalName, base.name),
      vatId: request.identifier.display,
      address: (
        street: pick(PartyField.street, CompanyField.street, typed.street),
        postalCode: pick(PartyField.postalCode, CompanyField.postalCode, typed.postalCode),
        city: pick(PartyField.city, CompanyField.city, typed.city),
        country: country,
        // the region belongs to the address it was entered with
        subdivision: country == typed.country ? typed.subdivision : '',
      ),
    ),
    provenance: provenance,
    result: result,
  );
}
