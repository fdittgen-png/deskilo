// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The suppliers as the pages show them while the app is being filmed. The key of a supplier is the member or billing
// customer it is linked to, so that somebody who sells and buys is one invented person, else its own id. Nothing made
// here is saved, printed or exported: what is no page reads the suppliers as the server sent them.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../domain/supplier_contact.dart';

/// Supplier id → the key its invented name is made from, for the suppliers of [links] that are a person of the business.
Map<String, String> recordingSupplierKeys(Iterable<SupplierPartyMember> links) {
  final keys = <String, String>{};
  for (final link in links) {
    // a supplier may be several people of the business: the first one names it, everywhere the same
    if (link.memberId case final member? when member.isNotEmpty) keys.putIfAbsent(link.supplierId, () => member);
  }
  return keys;
}

/// The person [contact] known at a supplier, invented under the key the supplier has in [keys] and the contact's own id;
/// the role stays, the note becomes a reference.
SupplierContact recordingSupplierContact(SupplierContact contact, Map<String, String> keys) {
  // two contacts of one supplier are two people, and neither is the supplier
  final key = '${keys[contact.supplierId] ?? contact.supplierId}/${contact.id}';
  final shown = recordingContact(key, email: contact.email, phone: contact.phone);
  return SupplierContact(
    id: contact.id,
    supplierId: contact.supplierId,
    name: recordingName(key, contact.name),
    roleId: contact.roleId,
    email: shown.email,
    phone: shown.phone,
    note: recordingReference(contact.note),
    preferred: contact.preferred,
    retired: contact.retired,
  );
}

/// The source record [review] waits on, its name and number invented under its own id: whose supplier it is, is what a
/// person still decides. The decision names the record by its id, so it works on the true one.
SupplierReview recordingSupplierReview(SupplierReview review) => SupplierReview(
  id: review.id,
  reason: review.reason,
  sourceName: recordingName(review.id, review.sourceName),
  sourceIdentifier: recordingRegistration(review.id, vatId: review.sourceIdentifier, legalId: '').vatId,
  candidateIds: review.candidateIds,
);

/// The bank details [revision] of the supplier [supplierId], holder and account invented under its key in [keys]; the
/// bank's code and what the check said about the account are references.
SupplierBankRevision recordingSupplierBank(SupplierBankRevision revision, String supplierId, Map<String, String> keys) {
  final key = keys[supplierId] ?? supplierId;
  return SupplierBankRevision(
    revision: revision.revision,
    accountHolder: recordingName(key, revision.accountHolder),
    iban: recordingAccount(key, revision.iban),
    bic: recordingReference(revision.bic),
    validation: revision.validation,
    detail: recordingReference(revision.detail),
    changedAt: revision.changedAt,
  );
}

/// [supplier] with everything it could be found by replaced, under the invented name of [keys]. Its number, country,
/// region and state stay; an empty field stays empty.
Supplier recordingSupplier(Supplier supplier, Map<String, String> keys) {
  final key = keys[supplier.id] ?? supplier.id;
  final shown = recordingContact(key, street: supplier.street, postalCode: supplier.postalCode);
  return Supplier(
    id: supplier.id,
    number: supplier.number,
    name: recordingName(key, supplier.name),
    taxIdEntered: recordingRegistration(key, vatId: supplier.taxIdEntered, legalId: '').vatId,
    taxIdentifier: recordingRegistration(key, vatId: supplier.taxIdentifier, legalId: '').vatId,
    taxIdKind: supplier.taxIdKind,
    street: shown.street,
    postalCode: shown.postalCode,
    city: recordingTown(key, supplier.city),
    countryCode: supplier.countryCode,
    subdivision: supplier.subdivision,
    // free text that may hold a name, an address or a number: the invented name stands for it whole
    contact: recordingName(key, supplier.contact),
    status: supplier.status,
    bankRevision: supplier.bankRevision,
  );
}
