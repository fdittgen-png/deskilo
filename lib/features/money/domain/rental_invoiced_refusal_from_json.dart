// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A rental that is on an invoice is neither invoiced again nor moved. The server refuses both with a code it also uses for
// other things and names the rental and its invoice in the refusal's details; this reads them.
import 'dart:convert';

import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';

/// What the refusal says: the place that is rented, the first day of the rental, and the invoice it is on.
typedef RentalInvoicedRefusal = ({String place, DateTime day, String number, String invoiceId});

/// [refusal] read as that of a rental on an invoice. Null when it is another refusal, or when its details lack anything
/// the sentence needs: the person then reads the general message.
RentalInvoicedRefusal? rentalInvoicedRefusalOf(Refusal refusal) {
  if (refusal.code != DkCode.dki04) return null;
  final Object? details;
  try {
    details = jsonDecode(refusal.details ?? '{}');
  } on FormatException catch (e, st) {
    TraceLogger.instance.log(
      TraceLevel.debug,
      'money',
      'the detail of a refusal that names an invoice was not read',
      error: e,
      stackTrace: st,
    );
    return null;
  }
  if (details case {
    'reason': 'rental_invoiced',
    'place': final String place,
    'day': final String day,
    'number': final String number,
    'invoice_id': final String invoiceId,
  } when place.isNotEmpty && number.isNotEmpty && invoiceId.isNotEmpty) {
    final date = DateTime.tryParse(day);
    if (date != null) return (place: place, day: date, number: number, invoiceId: invoiceId);
  }
  return null;
}
