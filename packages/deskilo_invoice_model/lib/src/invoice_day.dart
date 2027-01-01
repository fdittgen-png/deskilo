// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day of an invoice. The moment it was issued at reads on the clock of the business that issued it
// (`Invoice.fromRow`); a day, which is the first of a period or a booking date, is compared with that day. Compared with
// the moment it would be read on the clock of the device.
import 'invoice.dart';

extension InvoiceDay on Invoice {
  /// The calendar day it was issued on, date-only, on the clock [issuedAt] carries.
  DateTime get issuedOn => DateTime(issuedAt.year, issuedAt.month, issuedAt.day);

  /// Whether it was issued in the days from [from] up to and without [to]: calendar days, on whatever clock they are given.
  bool issuedWithin(DateTime from, DateTime to) {
    DateTime day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
    final on = day(issuedAt);
    return !on.isBefore(day(from)) && on.isBefore(day(to));
  }
}
