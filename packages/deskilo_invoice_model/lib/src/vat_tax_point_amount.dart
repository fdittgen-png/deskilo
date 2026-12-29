// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the engine of the VAT tax point (vat_tax_point.dart) reads and answers: the payments of a document, and its dated amounts.
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';

import 'vat_untaxed_kinds.dart';

/// Money that settled part of a document — or, on a credit note, the
/// refund paid out. [cents] is positive either way.
class TaxPointPayment {
  const TaxPointPayment(this.on, this.cents);
  final DateTime on;
  final int cents;
}

/// How the id of an amount begins that a till sold on one day; the day follows it, never the id of a receipt.
const vatTillDocument = 'till:';

/// One dated amount of one invoice at one rate.
class VatTaxPointAmount {
  const VatTaxPointAmount({
    required this.invoiceId,
    required this.on,
    required this.percent,
    required this.grossCents,
    required this.netCents,
    required this.vatCents,
    this.atDelivery = false,
    this.abroad = false,
    this.category = '',
  });

  final String invoiceId;

  /// The tax point, a date on the workspace's calendar.
  final DateTime on;
  final double percent;
  final int grossCents;
  final int netCents;
  final int vatCents;

  /// Whether the amount is of goods that fell due with their delivery. Only the parts ([vatTaxPointParts]) say so; in a
  /// sum per day and rate goods and services are one amount.
  final bool atDelivery;

  /// Whether the amount is of work on buildings abroad, which no box of a return reads.
  final bool abroad;

  /// What a sale without VAT is to a return that asks for its kinds apart ([VatUntaxedKinds]); '' in every other return.
  final String category;

  /// The category the return states the amount in; '' where only its rate tells it apart.
  String get returnCategory => abroad ? vatAbroadCategory : category;

  /// Whether [on] lies in [start]..[end], both inclusive days.
  bool within(DateTime start, DateTime end) =>
      !on.isBefore(DateTime(start.year, start.month, start.day)) &&
      !on.isAfter(DateTime(end.year, end.month, end.day));
}
