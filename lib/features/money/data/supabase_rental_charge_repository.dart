// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two reads of what the rentals are charged: rental_charges_open_v1 and rental_charges_invoiced_v1.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/price_units.dart';
import '../domain/rental_charges.dart';

/// Reads which bookings' rents stand on an invoice, on the server of the space or on the host a booking was read from.
const rentalChargesInvoicedRpc = 'rental_charges_invoiced_v1';

/// Reads the rentals' charges from the server, which refuses whoever does not manage billing.
class SupabaseRentalChargeRepository implements RentalChargeRepository {
  const SupabaseRentalChargeRepository(this._client);

  final SupabaseClient _client;

  /// The charges [answer] of the read [name] holds, each as a reader.
  static List<JsonReader> _charges(Object? answer, String name) => [
    for (final row in JsonReader.of(answer, context: name).requiredList('charges'))
      JsonReader.of(row, context: 'rental charge'),
  ];

  @override
  Future<List<RentalToInvoice>> toInvoice(String workspaceId, {String? memberId}) async {
    final answer = await _client.rpc<Object?>(
      'rental_charges_open_v1',
      params: {'p_workspace_id': workspaceId, 'p_member_id': ?memberId},
    );
    return [
      for (final r in _charges(answer, 'rentals to invoice'))
        RentalToInvoice(
          chargeId: r.string('charge_id'),
          reservationId: r.string('reservation_id'),
          memberId: r.string('member_id'),
          customer: r.stringOrNull('customer') ?? '',
          place: r.stringOrNull('place') ?? '',
          startsAt: r.dateTime('starts_at'),
          endsAt: r.dateTime('ends_at'),
          unit: PriceUnit.of(r.stringOrNull('unit') ?? ''),
          units: r.integer('units'),
          unitFeeCents: r.integer('unit_fee_cents'),
          amountCents: r.integer('amount_cents'),
          vatPercent: r.number('vat_percent'),
          currency: r.string('currency'),
        ),
    ];
  }

  @override
  Future<List<RentalOnInvoice>> onInvoice(String workspaceId, {List<String>? reservationIds}) async {
    final answer = await _client.rpc<Object?>(
      rentalChargesInvoicedRpc,
      params: {'p_workspace_id': workspaceId, 'p_reservation_ids': ?reservationIds},
    );
    return [
      for (final r in _charges(answer, 'rentals on an invoice'))
        RentalOnInvoice(
          chargeId: r.string('charge_id'),
          reservationId: r.stringOrNull('reservation_id'),
          memberId: r.string('member_id'),
          place: r.stringOrNull('place') ?? '',
          startsAt: r.dateTimeOrNull('starts_at'),
          endsAt: r.dateTimeOrNull('ends_at'),
          amountCents: r.intOrNull('amount_cents'),
          cancelled: r.isTrue('cancelled'),
          invoiceId: r.string('invoice_id'),
          invoiceNumber: r.string('invoice_number'),
          lineId: r.string('line_id'),
          credited: r.isTrue('credited'),
        ),
    ];
  }
}
