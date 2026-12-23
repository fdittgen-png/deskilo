// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The suppliers as the pages show them while the app is being filmed. The key of a supplier is the member or billing
// customer it is linked to, so that somebody who sells and buys is one invented person, else its own id. Nothing made
// here is saved, printed or exported: what is no page reads the suppliers as the server sent them.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../../../core/privacy/recording_privacy.dart';

/// Supplier id → the key its invented name is made from, for the suppliers of [links] that are a person of the business.
Map<String, String> recordingSupplierKeys(Iterable<SupplierPartyMember> links) {
  final keys = <String, String>{};
  for (final link in links) {
    // a supplier may be several people of the business: the first one names it, everywhere the same
    if (link.memberId case final member? when member.isNotEmpty) keys.putIfAbsent(link.supplierId, () => member);
  }
  return keys;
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
