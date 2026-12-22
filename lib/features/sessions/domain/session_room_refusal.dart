// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refused room reservation, or a refused move or cancelling of one, as the server raises it (DKO17): the reason its detail
// names and the values the words need. Pure: the detail is a JSON text or anything else, and an unknown reason is
// named, never thrown.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/trace/trace_logger.dart';

/// Why a room reservation, its move or its cancelling, was refused.
enum SessionRoomRefusalReason {
  /// The request is not one the server knows how to read.
  shape('shape'),
  roomUnknown('room_unknown'),
  practitionerUnknown('practitioner_unknown'),

  /// Made for another practitioner, or by a person who practises nowhere here.
  notOwn('not_own'),

  /// A room is blocked only by whoever manages the services, and for nobody.
  purpose('purpose'),
  times('times'),
  past('past'),
  note('note'),

  /// The room is not open to a practitioner's own work, or not at that time.
  ownWorkClosed('own_work_closed'),
  hours('hours'),
  tooEarly('too_early'),
  tooLate('too_late'),
  tooShort('too_short'),
  tooLong('too_long'),

  /// Something holds the room then: [SessionRoomRefusal.by] says what.
  roomTaken('room_taken'),

  // moving and cancelling
  unknown('unknown'),
  notLive('not_live'),
  over('over'),
  cancelClosed('cancel_closed'),
  peopleBooked('people_booked'),

  // hiring a room for one's own work
  noHirePrice('no_hire_price'),

  /// Nobody is named to invoice the practitioner's hire to.
  noBillingCustomer('no_billing_customer'),

  /// The business has not chosen the service the hire is invoiced as.
  noHireService('no_hire_service'),

  /// The service chosen for it is not one the business has on offer.
  serviceUnknown('service_unknown'),

  /// Nothing is owed for the reservation, or not yet.
  hireNotDue('hire_not_due'),
  customerUnknown('customer_unknown'),

  /// A reason this app does not know.
  other('');

  const SessionRoomRefusalReason(this.wire);

  /// The reason as the server writes it.
  final String wire;
}

/// What already holds a room.
enum RoomHeldBy {
  classSession('class'),
  appointment('appointment'),
  reservation('reservation'),

  /// A booking of the place the room stands on.
  booking('booking');

  const RoomHeldBy(this.wire);

  /// The holder as the server writes it.
  final String wire;
}

/// A refusal of `reserve_session_room_once`, `move_session_room_reservation_v1` or
/// `cancel_session_room_reservation_v1`.
class SessionRoomRefusal {
  const SessionRoomRefusal._(this.reason, this._values);

  /// The refusal the server's [details] name.
  factory SessionRoomRefusal.of(String? details) {
    final values = JsonReader.of(_decoded(details), context: 'session_room_refusal');
    final wire = values.textOrAbsent('reason');
    return SessionRoomRefusal._(
      SessionRoomRefusalReason.values.where((r) => r.wire == wire).firstOrNull ?? SessionRoomRefusalReason.other,
      values,
    );
  }

  /// The object [details] holds; an empty one when there is none, which names no reason and is said as such.
  static Map<String, Object?> _decoded(String? details) {
    if (details == null || details.isEmpty) return const {};
    try {
      final decoded = jsonDecode(details);
      return decoded is Map<String, Object?> ? decoded : const {};
    } on FormatException catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'sessions', 'room refusal: the detail is no JSON', error: e, stackTrace: st);
      return const {};
    }
  }

  final SessionRoomRefusalReason reason;
  final JsonReader _values;

  /// What holds the room; a reservation for a word a newer server writes.
  RoomHeldBy get by =>
      RoomHeldBy.values.where((b) => b.wire == _values.textOrAbsent('by')).firstOrNull ?? RoomHeldBy.reservation;

  /// The start and the end the refusal names, as wall times of the business (`08:00`).
  String get from => _values.textOrAbsent('from') ?? '';
  String get until => _values.textOrAbsent('until') ?? '';

  /// The number the refusal names under [key] (`minutes`, `days`, `hours`, `people`, `max`); 0 when it names none.
  int number(String key) => _values.intOrAbsent(key) ?? 0;
}
