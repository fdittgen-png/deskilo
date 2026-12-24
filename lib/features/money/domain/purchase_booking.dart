// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the books take from a purchase beside its lines, as the server reads it with the document.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// One settlement of a bill, or of a credit note set against a bill: the day it is reported for and its amount.
typedef SettledPart = ({DateTime day, int amountCents});

/// The day a purchase is booked, whether the tax of its services waits for the money, and what settled it.
class PurchaseBooking {
  const PurchaseBooking({
    this.bookedOn,
    this.serviceTaxWaits = false,
    this.creditApplied = false,
    this.settlements = const [],
  });

  /// Reads the keys an older server does not send as absent: the document's own dates then answer.
  factory PurchaseBooking.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase booking');
    return PurchaseBooking(
      bookedOn: DateTime.tryParse(r.stringOr('booked_on')),
      serviceTaxWaits: r.boolOr('service_tax_waits', fallback: false),
      creditApplied: r.boolOr('credit_applied', fallback: false),
      settlements: r.raw('settlements') is! List
          ? const []
          : r.objects('settlements', (s) => (day: DateTime.parse(s.string('day')), amountCents: s.integer('amount_cents'))),
    );
  }

  /// The document's date, else the day it came in, else the day it was approved.
  final DateTime? bookedOn;

  /// Whether the supplier's country makes the tax of a service due with the money. The server decides it.
  final bool serviceTaxWaits;

  /// Whether the document is a credit note that was applied: set against its bill, owed by the supplier, or both.
  final bool creditApplied;

  /// What settled the document and was not reversed, in the order it was recorded.
  final List<SettledPart> settlements;
}
