// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the rentals of the customers are charged, and which invoice each charge is on. A charge waits until an invoice of the
// customer takes it, and waits again when that invoice is voided.
import 'price_units.dart';

/// A rental that no invoice has taken yet: what an invoice of [memberId] can bill. Rentals still to come are among them.
class RentalToInvoice {
  const RentalToInvoice({
    required this.chargeId,
    required this.reservationId,
    required this.memberId,
    required this.customer,
    required this.place,
    required this.startsAt,
    required this.endsAt,
    required this.unit,
    required this.units,
    required this.unitFeeCents,
    required this.amountCents,
    required this.vatPercent,
    required this.currency,
  });

  final String chargeId;
  final String reservationId;

  /// The customer who rents, and the name to show for them.
  final String memberId;
  final String customer;

  /// The name of the place as it was charged.
  final String place;
  final DateTime startsAt;
  final DateTime endsAt;

  /// What the price counts; null for a unit this app does not know.
  final PriceUnit? unit;
  final int units;
  final int unitFeeCents;

  /// The whole amount, with its VAT of [vatPercent].
  final int amountCents;
  final double vatPercent;
  final String currency;
}

/// Those of [rentals] that are invoiced now: the ones that began on or before [today], the business's own day. Later dates of
/// a repeated rental stay for a later invoice. [dayOf] answers the business's day of an instant.
List<RentalToInvoice> rentalsDue(
  Iterable<RentalToInvoice> rentals, {
  required DateTime today,
  required DateTime Function(DateTime instant) dayOf,
}) => [
  for (final r in rentals)
    if (!dayOf(r.startsAt).isAfter(today)) r,
];

/// A rental that is on an issued invoice, and what became of both since.
class RentalOnInvoice {
  const RentalOnInvoice({
    required this.chargeId,
    required this.reservationId,
    required this.memberId,
    required this.place,
    required this.startsAt,
    required this.endsAt,
    required this.amountCents,
    required this.cancelled,
    required this.invoiceId,
    required this.invoiceNumber,
    required this.lineId,
    required this.credited,
  });

  final String chargeId;

  /// The booking; null once it was deleted, as are its times.
  final String? reservationId;
  final String memberId;
  final String place;
  final DateTime? startsAt;
  final DateTime? endsAt;

  /// Null for whoever runs the desk without managing billing: they read the invoice's number alone.
  final int? amountCents;

  /// Whether the rental was cancelled after it was invoiced.
  final bool cancelled;
  final String invoiceId;
  final String invoiceNumber;

  /// The line of the invoice that bills this rental: what a credit note takes back.
  final String lineId;

  /// Whether credit notes took the whole line back.
  final bool credited;

  /// Whether the customer still pays for a rental that no longer takes place.
  bool get awaitsCredit => cancelled && !credited;
}

/// Reads which rentals are on an invoice and which are not, for whoever manages billing. Of bookings named one by one, the
/// person they belong to and whoever runs the desk read the invoice too.
abstract interface class RentalChargeRepository {
  /// The rentals of [workspaceId] that no invoice has taken, the earliest first; those of [memberId] alone when named.
  Future<List<RentalToInvoice>> toInvoice(String workspaceId, {String? memberId});

  /// The rentals of [workspaceId] that are on an invoice, the earliest first; those of [reservationIds] alone when named.
  Future<List<RentalOnInvoice>> onInvoice(String workspaceId, {List<String>? reservationIds});
}
