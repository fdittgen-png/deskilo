// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two reads of the rentals' charges: what is asked of the server, and what its answers become.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_rental_charge_repository.dart';
import 'package:deskilo/features/money/domain/price_units.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

void main() {
  final asked = <String, Object?>{};

  /// The repository on a server that answers every call with the one [charge], and notes what it was asked.
  SupabaseRentalChargeRepository answering(Map<String, Object?> charge) {
    final client = SupabaseClient('http://localhost', 'key', httpClient: MockClient((request) async {
      asked[request.url.pathSegments.last] = jsonDecode(request.body);
      return http.Response(
        jsonEncode({'charges': [charge]}),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }));
    addTearDown(client.dispose);
    return SupabaseRentalChargeRepository(client);
  }

  /// The repository on a server from before a list of bookings could be asked for: it knows no such argument, answers any
  /// other call with a rental on invoice F-2026-0012, and notes each call it was asked.
  SupabaseRentalChargeRepository beforeTheList(List<Object?> calls) {
    final client = SupabaseClient('http://localhost', 'key', httpClient: MockClient((request) async {
      final args = jsonDecode(request.body) as Map<String, Object?>;
      calls.add(args);
      final unknown = args.containsKey('p_reservation_ids');
      return http.Response(
        jsonEncode(unknown
            ? {'code': PgCode.pgrstFunctionNotFound, 'message': 'not found'}
            : {
                'charges': [
                  {
                    'charge_id': 'c1',
                    'reservation_id': 'r1',
                    'member_id': 'm1',
                    'amount_cents': 9000,
                    'cancelled': false,
                    'invoice_id': 'i1',
                    'invoice_number': 'F-2026-0012',
                    'line_id': 'l1',
                    'credited': false,
                  },
                ],
              }),
        unknown ? 404 : 200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }));
    addTearDown(client.dispose);
    return SupabaseRentalChargeRepository(client);
  }

  setUp(asked.clear);

  test('a server from before the list names the invoice of one booking, and of several none', () async {
    final calls = <Object?>[];
    final repository = beforeTheList(calls);
    expect((await repository.onInvoice('w1', reservationIds: ['r1'])).single.invoiceNumber, 'F-2026-0012');
    expect(calls, [
      {'p_workspace_id': 'w1', 'p_reservation_ids': ['r1']},
      {'p_workspace_id': 'w1', 'p_reservation_id': 'r1'},
    ]);
    expect(await repository.onInvoice('w1', reservationIds: ['r1', 'r2']), isEmpty);
  });

  test('a rental to invoice, of one customer', () async {
    final open = (await answering({
      'charge_id': 'c1',
      'reservation_id': 'r1',
      'member_id': 'm1',
      'customer': 'Atelier Lumi',
      'place': 'Bureau 1',
      'starts_at': '2027-06-01T08:00:00+00:00',
      'ends_at': '2027-06-01T10:00:00+00:00',
      'unit': 'half_day',
      'units': 1,
      'unit_fee_cents': 9000,
      'amount_cents': 9000,
      'vat_percent': 20,
      'currency': 'EUR',
    }).toInvoice('w1', memberId: 'm1')).single;
    expect(asked, {
      'rental_charges_open_v1': {'p_workspace_id': 'w1', 'p_member_id': 'm1'},
    });
    expect((open.unit, open.units, open.amountCents, open.vatPercent), (PriceUnit.halfDay, 1, 9000, 20.0));
    expect(open.startsAt.isAtSameMomentAs(DateTime.utc(2027, 6, 1, 8)), isTrue);
  });

  test('a rental on an invoice, whose booking is gone', () async {
    final on = (await answering({
      'charge_id': 'c1',
      'reservation_id': null,
      'member_id': 'm1',
      'place': 'Bureau 1',
      'starts_at': null,
      'ends_at': null,
      'amount_cents': 9000,
      'cancelled': true,
      'invoice_id': 'i1',
      'invoice_number': 'F-2026-0012',
      'line_id': 'l1',
      'credited': false,
    }).onInvoice('w1')).single;
    expect(asked, {
      'rental_charges_invoiced_v1': {'p_workspace_id': 'w1'},
    });
    expect((on.reservationId, on.startsAt, on.invoiceNumber, on.lineId), (null, null, 'F-2026-0012', 'l1'));
    expect(on.awaitsCredit, isTrue);
  });
}
