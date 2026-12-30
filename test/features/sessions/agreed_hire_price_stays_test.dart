// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo keeps the price of a hired room as the server does: what was agreed stays when the practitioner is employed
// later, and is invoiced once; a room reserved while employed costs nothing.
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart' show StandaloneIssued;
import 'package:deskilo/features/sessions/data/in_memory_session_room_hire.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';

const RoomCaller _emil = (manages: false, reserves: true, practitionerId: 'emil');
final _tokyo = workspaceLocationOf('Asia/Tokyo');

/// A studio in Tokyo that hires its room out at 18.00 an hour, where time passes and Emil can become an employee.
class _Studio {
  DateTime now = kTestNow;
  bool employed = false;
  final issued = <int>[];

  late final InMemorySessionRoomHire port = InMemorySessionRoomHire(
    reservations: InMemorySessionRoomReservations(
      rooms: (_) async => const [SessionRoom(id: 't', name: 'Treatment room', kind: 'Treatment')],
      practitioners: (_) async => {'emil': 'Emil Brandt'},
      caller: (_) => _emil,
      now: () => now,
      wall: (at) => tz.TZDateTime.from(at, _tokyo),
      rules: (_) => const RoomReserveRules(ownWork: true),
      cancelsLate: (held) => port.hires(held),
      seed: (_) => const [],
    ),
    store: RoomHireStore(customers: {'emil': 'member-kessler'}),
    caller: (_) => _emil,
    finance: (_) => false,
    bills: (_) => true,
    lines: (_) async => const [
      PriceRuleLine(place: (kind: RentalPlaceKind.sessionRoom, id: 't'), unit: PriceUnit.hour, priceMinor: 1800),
    ],
    rules: (_) => (currency: 'EUR', lateSharePercent: 50, cancelHours: 24, location: _tokyo, hasService: true),
    now: () => now,
    issue: (ws, {required memberId, required roomId, required terms, required charge, required requestId}) async {
      issued.add(charge.amountMinor);
      return StandaloneIssued(invoiceId: 'i${issued.length}', number: 'F-${issued.length}', replayed: false);
    },
    employed: (_, _, _) => employed,
  );

  /// [hour] o'clock on the business's clock, [days] from today.
  DateTime at(int days, int hour) {
    final today = tz.TZDateTime.from(kTestNow, _tokyo);
    return tz.TZDateTime(_tokyo, today.year, today.month, today.day + days, hour);
  }

  /// Emil reserves the room two days ahead from [from] to [until]; answers the reservation's id.
  Future<String> reserve(String request, int from, int until) async => (await port.reserve(
    'ws-1',
    requestId: request,
    request: RoomReserveRequest(roomId: 't', purpose: RoomPurpose.ownWork, startsAt: at(2, from), endsAt: at(2, until)),
  )).reservationId;
}

void main() {
  test('agreed first and employed later: the room is invoiced once at the agreed price', () async {
    final studio = _Studio();
    final agreed = await studio.reserve('q1', 9, 12);
    studio.employed = true;
    final asEmployee = await studio.reserve('q2', 14, 16);
    studio.now = studio.at(3, 9);

    final holds = await studio.port.holds('ws-1', from: studio.at(2, 0), to: studio.at(3, 0));
    expect(holds, hasLength(2));
    final first = await studio.port.invoice('ws-1', reservationId: agreed, requestId: 'i1');
    final again = await studio.port.invoice('ws-1', reservationId: agreed, requestId: 'i2');
    expect(studio.issued, [5400]);
    expect((again.invoiceId, again.replayed), (first.invoiceId, true));

    expect((await studio.port.record('ws-1', asEmployee)).terms, isNull);
    await expectLater(
      studio.port.invoice('ws-1', reservationId: asEmployee, requestId: 'i3'),
      throwsA(isA<PostgrestException>().having((e) => e.details, 'details', contains('hire_not_due'))),
    );
  });

  test('cancelled late after the employment was entered it still costs its share', () async {
    final studio = _Studio();
    final agreed = await studio.reserve('q1', 9, 12);
    studio.employed = true;
    studio.now = studio.at(2, 7);

    expect((await studio.port.record('ws-1', agreed)).cancelNowMinor, 2700);
    await studio.port.cancel('ws-1', requestId: 'c1', reservationId: agreed);
    final charge = (await studio.port.record('ws-1', agreed)).charge;
    expect((charge?.late, charge?.amountMinor), (true, 2700));
  });
}
