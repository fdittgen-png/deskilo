// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom the page a person is on is about, read from its address alone: what is started from the search or from "New"
// begins with that customer or supplier.
import '../core/navigation/routes.dart';

/// The customer or the supplier a page is about, by id: exactly one of the two is set.
typedef AddressParty = ({String? customer, String? supplier});

/// Whom the page at [address] is about: a supplier's record, a customer's invoices, or the customers with a record open;
/// null where the page is about nobody.
AddressParty? addressParty(Uri address) {
  final about = switch (address.pathSegments) {
    ['money', 'suppliers', final id] => (customer: null, supplier: id),
    ['invoices', 'customer', final id] => (customer: id, supplier: null),
    ['money', 'customers'] => (customer: address.queryParameters[Routes.customerQuery], supplier: null),
    _ => null,
  };
  return (about?.customer ?? about?.supplier ?? '').isEmpty ? null : about;
}
