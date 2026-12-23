// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a new invoice of a customer's rentals is asked for, and the line each rental becomes on it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'rental_charges.dart';
import 'standalone_line.dart';

/// Which rentals of which customer a new invoice is opened with, as `Routes.invoicingRentalsOf` writes it.
class RentalInvoiceRequest {
  const RentalInvoiceRequest({required this.customerId, this.reservationIds = const {}});

  /// The query parameters that name the customer and, once for each, the rentals.
  static const customerQuery = 'customer';
  static const rentalQuery = 'rental';

  final String customerId;

  /// The rentals to invoice, also those still to come; none named: every open one up to today.
  final Set<String> reservationIds;

  /// The request in the address's [query]; null when it names no customer or no rental.
  static RentalInvoiceRequest? of(Map<String, List<String>> query) {
    final customer = query[customerQuery]?.firstOrNull ?? '';
    final rentals = {...?query[rentalQuery]}..remove('');
    if (customer.isEmpty || rentals.isEmpty) return null;
    return RentalInvoiceRequest(customerId: customer, reservationIds: rentals..remove('due'));
  }

  /// Those of the open rentals [open] that are asked for. [today] and [dayOf] are those of [rentalsDue].
  List<RentalToInvoice> pick(
    Iterable<RentalToInvoice> open, {
    required DateTime today,
    required DateTime Function(DateTime instant) dayOf,
  }) {
    final own = open.where((r) => r.memberId == customerId);
    return reservationIds.isEmpty
        ? rentalsDue(own, today: today, dayOf: dayOf)
        : [...own.where((r) => reservationIds.contains(r.reservationId))];
  }
}

/// The line that bills [rental], to be shown until the server writes its own from the charge. [wall] answers the
/// business's clock at an instant.
StandaloneLine rentalInvoiceLine(RentalToInvoice rental, {required DateTime Function(DateTime instant) wall}) {
  String at(DateTime instant) => wall(instant).toIso8601String().substring(0, 16);
  final unit = rental.unit?.wire ?? '';
  return StandaloneLine(
    reservationChargeId: rental.chargeId,
    description: rental.place,
    quantity: '${rental.units}',
    unitCode: unit,
    unitLabel: unit.replaceAll('_', ' '),
    unitPrice: minorToText(rental.unitFeeCents, rental.currency),
    grossPrice: true,
    supply: 'property',
    textFacts: {
      'kind': 'rental',
      'version': 1,
      'values': {'place': rental.place, 'from': at(rental.startsAt), 'until': at(rental.endsAt)},
    },
  );
}
