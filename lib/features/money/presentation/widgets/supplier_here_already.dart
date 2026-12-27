// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form of a new supplier is compared by with who is here already, and who of them can become a supplier.
import '../../../../core/parties/party_values.dart';
import '../../../../core/people/same_person.dart';

/// The business whose records a new supplier is compared with, and the person the form was opened for, if any.
typedef SupplierAsksIn = ({String workspaceId, String? personId});

/// What a second record of the same supplier is found by. The one contact field holds an address or a number, told apart
/// by the @.
PersonFacts supplierFacts(PartyValues party, String contact) {
  final isEmail = contact.contains('@');
  return PersonFacts(
    name: party.name,
    vatId: party.vatId,
    email: isEmail ? contact : '',
    phone: !isEmail && contact.contains(RegExp(r'\d')) ? contact : '',
    postalCode: party.address.postalCode,
    country: party.address.country,
  );
}

/// Whether [hit] is a person the form can go on for: a member or a customer, as on their own page, who supplies nothing
/// yet.
bool maySupplyToo(PersonHit hit) =>
    (hit.kind == PersonHitKind.member || hit.kind == PersonHitKind.customer) &&
    !hit.archived &&
    !hit.roles.contains('supplier');
