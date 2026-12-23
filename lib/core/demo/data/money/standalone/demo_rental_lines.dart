// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a draft that bill a rental, under the server's rules: each is written anew from its charge, whatever the
// caller sent, and a rental that is on an invoice already is refused.
import 'dart:convert' show jsonEncode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay, minorToText;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../codes/dk_code.dart';
import '../../demo_rental_charges.dart';
import '../../demo_rentals_domain.dart' show PriceUnit;
import 'demo_standalone_domain.dart';

/// The UN/ECE codes of the units a rental is charged in; a half day has none.
const _unEce = {
  PriceUnit.hour: 'HUR',
  PriceUnit.halfDay: '',
  PriceUnit.day: 'DAY',
  PriceUnit.week: 'WEE',
  PriceUnit.month: 'MON',
  PriceUnit.year: 'ANN',
};

/// The refusal of what cannot be done with [charge] because it is on the invoice [id] numbered [number].
PostgrestException demoRentalInvoiced(
  DemoRentalCharges rentals,
  DemoRentalCharge charge, {
  required String id,
  required String number,
}) => PostgrestException(
  message: 'the rental is on an invoice',
  code: DkCode.dki04,
  details: jsonEncode({
    'reason': 'rental_invoiced',
    'invoice_id': id,
    'number': number,
    'place': rentals.books.place(charge.place),
    'day': isoDay(rentals.localHours(charge).from),
  }),
);

/// The hour and minute of [at] as the server writes them.
String _clock(DateTime at) => at.toIso8601String().substring(11, 16);

/// The draft line of [charge] under the identity [lineId].
StandaloneLine _lineOf(DemoRentalCharges rentals, DemoRentalCharge charge, String? lineId) {
  final (:from, :until) = rentals.localHours(charge);
  final place = rentals.books.place(charge.place);
  final sameDay = isoDay(from) == isoDay(until);
  return StandaloneLine(
    lineId: lineId,
    reservationChargeId: charge.chargeId,
    description: [
      if (place.isNotEmpty) place,
      isoDay(from),
      '${_clock(from)}–${sameDay ? '' : '${isoDay(until)} '}${_clock(until)}',
    ].join(', '),
    quantity: '${charge.quote.units}',
    unitCode: charge.quote.unit.wire,
    unitLabel: charge.quote.unit.wire.replaceAll('_', ' '),
    unEceCode: _unEce[charge.quote.unit] ?? 'C62',
    unitPrice: minorToText(charge.quote.unitPriceMinor, rentals.books.currency),
    grossPrice: true,
    supply: 'property',
    textFacts: {
      'kind': 'rental',
      'version': 1,
      'values': {
        'place': place,
        'from': '${isoDay(from)}T${_clock(from)}',
        'until': '${isoDay(until)}T${_clock(until)}',
      },
    },
  );
}

/// The [lines] of a draft for [memberId] with those of rentals written anew, what is missing, and the VAT rate each
/// rental was charged at, by its charge. A rental that is on an invoice is refused at once.
({List<StandaloneLine> lines, List<String> missing, Map<String, double> rates}) demoRentalLines(
  DemoRentalCharges? rentals,
  String memberId,
  List<StandaloneLine> lines,
) {
  final out = <StandaloneLine>[];
  final missing = <String>[];
  final rates = <String, double>{};
  for (final (i, line) in lines.indexed) {
    final id = line.reservationChargeId;
    final charge = id == null ? null : rentals?.chargeOf(memberId, id);
    var written = line;
    if (id != null && (charge == null || rentals == null)) {
      missing.add('line_${i + 1}_rental');
    } else if (id != null && rates.containsKey(id)) {
      missing.add('line_${i + 1}_rental_twice');
    } else if (charge != null && rentals != null) {
      if (rentals.billedOn(charge.chargeId) case (:final invoice, line: _)) {
        throw demoRentalInvoiced(rentals, charge, id: invoice.id, number: invoice.number);
      }
      rates[charge.chargeId] = charge.vatPercent;
      if (rentals.counts(charge)) {
        written = _lineOf(rentals, charge, line.lineId);
      } else {
        missing.add('line_${i + 1}_rental_cancelled');
      }
    }
    out.add(written);
  }
  return (lines: out, missing: missing, rates: rates);
}
