// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rentals still to invoice, gathered per customer: what "To do" and the customer's page say of them.
import '../domain/rental_charges.dart';
import 'receivables.dart';

/// The rentals of one customer that are invoiced now: how many and their amounts, VAT included. [withVat] is false where
/// no VAT is charged on any of them.
typedef CustomerRentals = ({String customerId, String customer, Tally tally, bool withVat});

/// [rentals] gathered into one entry per customer, in the order their first rental comes. A repeated rental counts each of
/// its dates in the same entry.
List<CustomerRentals> rentalsByCustomer(Iterable<RentalToInvoice> rentals) {
  final entries = <String, CustomerRentals>{};
  for (final r in rentals) {
    final before = entries[r.memberId];
    entries[r.memberId] = (
      customerId: r.memberId,
      customer: r.customer,
      tally: (before?.tally ?? Tally.empty).plus(r.currency, r.amountCents),
      withVat: (before?.withVat ?? false) || r.vatPercent > 0,
    );
  }
  return [...entries.values];
}
