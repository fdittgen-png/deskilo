// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer or supplier beside what its linked business states about itself: which details differ, and the record with
// the details of the business taken over. Nothing here saves; the record's normal save does.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import 'billing_customer.dart';
import 'business_link.dart';
import 'supplier_saved_values.dart';

/// A detail that both the record and the linked business state.
enum LinkedDetail { name, street, postalCode, city, country, vatId, legalId }

/// One detail that differs: what the record has, and what the business states.
typedef DetailDifference = ({LinkedDetail detail, String mine, String theirs});

/// What the record of a customer has, by detail.
Map<LinkedDetail, String> customerDetails(BillingParty customer) => {
  LinkedDetail.name: customer.displayName,
  LinkedDetail.street: customer.draft.street,
  LinkedDetail.postalCode: customer.draft.postalCode,
  LinkedDetail.city: customer.draft.city,
  LinkedDetail.country: customer.draft.countryCode,
  LinkedDetail.vatId: customer.draft.vatId,
  LinkedDetail.legalId: customer.draft.legalId,
};

/// What the record of a supplier has, by detail; a supplier has no field for a registration number.
Map<LinkedDetail, String> supplierDetails(Supplier supplier) => {
  LinkedDetail.name: supplier.name,
  LinkedDetail.street: supplier.street,
  LinkedDetail.postalCode: supplier.postalCode,
  LinkedDetail.city: supplier.city,
  LinkedDetail.country: supplier.countryCode,
  LinkedDetail.vatId: supplier.taxIdEntered,
};

/// The details of [mine] that differ from [card], in the order a letter names them. A detail the business left empty is
/// no difference: taking it over would only lose what the record knows.
List<DetailDifference> differencesOf(Map<LinkedDetail, String> mine, BusinessCard card) => [
  for (final MapEntry(key: detail, value: own) in mine.entries)
    if (_theirs(card, detail).trim() case final theirs when theirs.isNotEmpty && _plain(detail, own) != _plain(detail, theirs))
      (detail: detail, mine: own.trim(), theirs: theirs),
];

/// Whether [taken] moves the address to another place, so that a region the record names may no longer be its own.
bool movesAddress(List<DetailDifference> taken) => taken.any(
  (d) => const {LinkedDetail.postalCode, LinkedDetail.city, LinkedDetail.country}.contains(d.detail),
);

/// [customer] with the details of [taken] as the business states them; every other field stays.
BillingPartyDraft customerWithTheirs(BillingParty customer, List<DetailDifference> taken) {
  final d = customer.draft;
  String of(LinkedDetail detail, String own) => _taken(taken, detail) ?? own;
  return BillingPartyDraft(
    courtesy: d.courtesy,
    firstName: d.firstName,
    lastName: d.lastName,
    company: of(LinkedDetail.name, d.company),
    street: of(LinkedDetail.street, d.street),
    postalCode: of(LinkedDetail.postalCode, d.postalCode),
    city: of(LinkedDetail.city, d.city),
    subdivision: movesAddress(taken) ? '' : d.subdivision,
    countryCode: of(LinkedDetail.country, d.countryCode),
    vatId: of(LinkedDetail.vatId, d.vatId),
    legalId: of(LinkedDetail.legalId, d.legalId),
    email: d.email,
    phone: d.phone,
  );
}

/// [supplier] with the details of [taken] as the business states them; every other field stays. A tax number taken over
/// is the business's own, so it is no longer the number of a VAT group. The draft names [supplier] as what was seen, so a
/// save writes the taken details alone, and none that somebody else changed since.
SupplierDraft supplierWithTheirs(Supplier supplier, List<DetailDifference> taken) {
  String of(LinkedDetail detail, String own) => _taken(taken, detail) ?? own;
  return SupplierDraft(
    id: supplier.id,
    name: of(LinkedDetail.name, supplier.name),
    number: supplier.number,
    taxId: of(LinkedDetail.vatId, supplier.taxIdEntered),
    taxIdKind: _taken(taken, LinkedDetail.vatId) == null ? supplier.taxIdKind : SupplierIdKind.vat,
    street: of(LinkedDetail.street, supplier.street),
    postalCode: of(LinkedDetail.postalCode, supplier.postalCode),
    city: of(LinkedDetail.city, supplier.city),
    countryCode: of(LinkedDetail.country, supplier.countryCode),
    subdivision: movesAddress(taken) ? '' : supplier.subdivision,
    contact: supplier.contact,
    seen: supplierSavedValues(SupplierDraft.of(supplier)),
  );
}

/// Whether two tax numbers are the same one, however they are spaced or written.
bool sameTaxNumber(String a, String b) => _plain(LinkedDetail.vatId, a) == _plain(LinkedDetail.vatId, b);

/// What the business states for [detail] among the differences [taken]; null when that detail does not differ.
String? _taken(List<DetailDifference> taken, LinkedDetail detail) =>
    taken.where((d) => d.detail == detail).firstOrNull?.theirs;

/// What [card] states for [detail].
String _theirs(BusinessCard card, LinkedDetail detail) => switch (detail) {
  LinkedDetail.name => card.legalName,
  LinkedDetail.street => card.street,
  LinkedDetail.postalCode => card.postalCode,
  LinkedDetail.city => card.city,
  LinkedDetail.country => card.countryCode,
  LinkedDetail.vatId => card.vatId,
  LinkedDetail.legalId => card.legalId,
};

/// [value] as it is compared: numbers and codes without their signs and spaces, words with single spaces.
String _plain(LinkedDetail detail, String value) => switch (detail) {
  LinkedDetail.country ||
  LinkedDetail.vatId ||
  LinkedDetail.legalId => value.replaceAll(RegExp('[^A-Za-z0-9]'), '').toUpperCase(),
  _ => value.trim().replaceAll(RegExp(r'\s+'), ' '),
};
