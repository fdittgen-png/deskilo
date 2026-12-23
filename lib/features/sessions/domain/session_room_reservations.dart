// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A room held for a practitioner, or blocked for nobody, as the server answers it: the holds of some days, which rooms are
// free at a time and why the others are not, and the reservation, its move and its cancelling. A hold the caller may only
// see says that the room is taken and when; whom it is for and what for is then absent, never guessed.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// What a room is reserved for: asked of whoever reserves, never worked out from how the practitioner is engaged.
enum RoomPurpose {
  /// The business's own sessions, given by the practitioner.
  business('business'),

  /// The practitioner's own clients.
  ownWork('own_work'),

  /// Nobody's: cleaning, maintenance.
  notBookable('not_bookable');

  const RoomPurpose(this.wire);

  /// The purpose as the server writes it.
  final String wire;

  /// The purpose [wire] names; null for one this app does not know.
  static RoomPurpose? of(String? wire) => values.where((p) => p.wire == wire).firstOrNull;
}

/// How a reservation stands: waiting for an approval (the room is held meanwhile), made, or cancelled.
enum RoomReservationState {
  requested('requested'),
  reserved('reserved'),
  cancelled('cancelled');

  const RoomReservationState(this.wire);

  /// The state as the server writes it.
  final String wire;

  /// The state [wire] names; [reserved] for one this app does not know, since a listed one holds its room.
  static RoomReservationState of(String? wire) => values.where((s) => s.wire == wire).firstOrNull ?? reserved;
}

/// How the hire of a reservation stands with its invoice, for whoever issues invoices and reads nothing else of it.
enum RoomHireState {
  /// It will be invoiced once the room was used.
  toCome('to_come'),

  /// It is owed and on no invoice yet.
  due('due'),

  /// It is on an invoice.
  invoiced('invoiced');

  const RoomHireState(this.wire);

  /// The state as the server writes it.
  final String wire;

  /// The state [wire] names; null when none is named, and for one this app does not know.
  static RoomHireState? of(String? wire) => values.where((s) => s.wire == wire).firstOrNull;
}

/// Who made or last moved a reservation: by name, and whether they acted for the business rather than as its practitioner.
@immutable
class RoomActor {
  const RoomActor({required this.name, required this.business});

  /// The person [r] names; null when the server names nobody.
  static RoomActor? read(JsonReader? r) =>
      r == null ? null : RoomActor(name: r.stringOr('name'), business: r.boolOr('business', fallback: false));

  final String name;
  final bool business;
}

/// What a hold is, for whom it is and what for: known only to whom it is for and to whoever manages the services. Whoever
/// only issues invoices knows of a hired one its time, its practitioner and its [hire].
@immutable
class RoomHoldDetails {
  const RoomHoldDetails({
    required this.reservationId,
    required this.state,
    required this.purpose,
    required this.startsAt,
    required this.endsAt,
    this.practitionerId,
    this.practitioner = '',
    this.note = '',
    this.madeBy,
    this.movedBy,
    this.hire,
  });

  final String reservationId;
  final RoomReservationState state;

  /// Null for a purpose this app does not know, and for a reader who is not told it.
  final RoomPurpose? purpose;

  /// The time reserved, without the buffers the hold adds.
  final DateTime startsAt, endsAt;

  /// Whom it is for; null and '' for a room blocked for nobody.
  final String? practitionerId;
  final String practitioner;
  final String note;

  /// Who reserved it, and who moved it last; null where the server names nobody, and for one never moved.
  final RoomActor? madeBy, movedBy;

  /// How its hire stands; named only to whoever reads the reservation for its invoice alone.
  final RoomHireState? hire;

  /// Whether it is hired out as far as its reader is told: held for the practitioner's own clients, or read for its invoice.
  bool get forHire => purpose == RoomPurpose.ownWork || hire != null;

  /// Whether the business had the last word on its time: its practitioner then cancels it for nothing.
  bool get setByBusiness => (movedBy ?? madeBy)?.business ?? false;

  /// Whether a session of [practitioner] running from [from] to [to] is given inside it: held for the business's
  /// sessions, approved, and around the whole session.
  bool admits(String practitioner, DateTime from, DateTime to) =>
      state == RoomReservationState.reserved &&
      purpose == RoomPurpose.business &&
      practitionerId == practitioner &&
      !from.isBefore(startsAt) &&
      !to.isAfter(endsAt);
}

/// A room taken from [heldFrom] to [heldUntil], buffers included.
@immutable
class RoomHold {
  const RoomHold({
    required this.roomId,
    required this.room,
    required this.heldFrom,
    required this.heldUntil,
    this.mine = false,
    this.details,
  });

  /// One element of `session_room_reservations_v1`.
  factory RoomHold.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_room_reservations_v1');
    return RoomHold(
      roomId: r.string('room_id'),
      room: r.stringOr('room'),
      heldFrom: r.dateTime('held_from'),
      heldUntil: r.dateTime('held_until'),
      mine: r.boolOr('mine', fallback: false),
      // the server leaves the rest out for whoever may only see the room
      details: r.stringOrNull('reservation_id') == null
          ? null
          : RoomHoldDetails(
              reservationId: r.string('reservation_id'),
              state: RoomReservationState.of(r.stringOrNull('state')),
              purpose: RoomPurpose.of(r.stringOrNull('purpose')),
              startsAt: r.dateTime('starts_at'),
              endsAt: r.dateTime('ends_at'),
              practitionerId: r.stringOrNull('practitioner_id'),
              practitioner: r.stringOr('practitioner'),
              note: r.stringOr('note'),
              madeBy: RoomActor.read(r.objectOrNull('made_by')),
              movedBy: RoomActor.read(r.objectOrNull('moved_by')),
              hire: RoomHireState.of(r.stringOrNull('hire')),
            ),
    );
  }

  final String roomId;
  final String room;
  final DateTime heldFrom, heldUntil;

  /// Whether it is held for the caller's own practitioner.
  final bool mine;

  /// Null for whoever may only see that the room is taken.
  final RoomHoldDetails? details;

  /// Whether the room is taken at any moment from [from] to [to]; touching times do not meet.
  bool meets(DateTime from, DateTime to) => heldFrom.isBefore(to) && heldUntil.isAfter(from);

  /// What names it among the holds on screen: its reservation, or its room and start when that is all there is.
  String get key => details?.reservationId ?? '$roomId@${heldFrom.millisecondsSinceEpoch}';
}

/// Who the caller may reserve for: themselves as the practitioner [practitionerId], or [forAnyone] and nobody.
@immutable
class RoomReserveOptions {
  const RoomReserveOptions({required this.forAnyone, this.practitionerId});

  /// The answer of `session_room_reserve_options_v1`; which rooms are free is asked per time.
  factory RoomReserveOptions.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_room_reserve_options_v1');
    return RoomReserveOptions(
      forAnyone: r.boolOr('for_anyone', fallback: false),
      practitionerId: r.stringOrNull('practitioner_id'),
    );
  }

  final bool forAnyone;

  /// The caller's own practitioner; null when they practise nothing here.
  final String? practitionerId;
}

/// One room at the time asked about: free, or not and why.
@immutable
class RoomAvailability {
  const RoomAvailability({required this.roomId, required this.name, this.waits = false, this.refusal});

  /// One element of `session_room_reserve_check_v1`. [encode] writes the refusal back as the JSON text its words read.
  factory RoomAvailability.fromJson(Object? json, {required String Function(Object value) encode}) {
    final r = JsonReader.of(json, context: 'session_room_reserve_check_v1');
    return RoomAvailability(
      roomId: r.string('room_id'),
      name: r.stringOr('name'),
      waits: r.boolOr('waits', fallback: false),
      refusal: r.boolOr('free', fallback: false) ? null : encode(r.objectOrEmpty('refusal')),
    );
  }

  final String roomId;
  final String name;

  /// Whether a reservation would wait for an approval.
  final bool waits;

  /// The detail of the refusal a reservation would meet; null when the room is free.
  final String? refusal;

  bool get free => refusal == null;
}

/// The question which rooms are free: for [purpose] from [from] to [to], or where the reservation [movingId] can go.
typedef RoomCheck = ({String workspaceId, RoomPurpose purpose, DateTime from, DateTime to, String? movingId});

/// A reservation as asked for.
@immutable
class RoomReserveRequest {
  const RoomReserveRequest({
    required this.roomId,
    required this.purpose,
    required this.startsAt,
    required this.endsAt,
    this.practitionerId,
    this.note = '',
  });

  final String roomId;
  final RoomPurpose purpose;
  final DateTime startsAt, endsAt;

  /// Null for a room blocked for nobody, and for oneself.
  final String? practitionerId;
  final String note;

  /// Everything it says as one text: two requests of the same text are one intent.
  String get intent => [
    roomId,
    purpose.wire,
    startsAt.millisecondsSinceEpoch,
    endsAt.millisecondsSinceEpoch,
    practitionerId ?? '',
    note.trim(),
  ].join('|');
}

/// What a command on a reservation answered.
@immutable
class RoomReservationAnswer {
  const RoomReservationAnswer({
    required this.reservationId,
    required this.state,
    this.startsAt,
    this.endsAt,
    this.sessionsLeft = 0,
    this.lateCharge = false,
  });

  /// The answer of the three commands, and of `session_request_outcome`.
  factory RoomReservationAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_room_reservation');
    return RoomReservationAnswer(
      reservationId: r.string('reservation_id'),
      state: RoomReservationState.of(r.stringOrNull('state')),
      startsAt: r.dateTimeOrNull('starts_at'),
      endsAt: r.dateTimeOrNull('ends_at'),
      sessionsLeft: r.intOrNull('sessions_left') ?? 0,
      lateCharge: r.boolOr('late_charge', fallback: false),
    );
  }

  final String reservationId;
  final RoomReservationState state;

  /// The time now reserved; null in the answer of a cancelling.
  final DateTime? startsAt, endsAt;

  /// How many sessions given inside a cancelled reservation stay on the timetable.
  final int sessionsLeft;

  /// Whether cancelling it that late costs its practitioner a share of its price.
  final bool lateCharge;

  /// Whether somebody else still decides on it.
  bool get pending => state == RoomReservationState.requested;
}

/// Where rooms are reserved. A refusal is the server's (DKO17 with its reason, DKN01).
abstract interface class SessionRoomReservationPort {
  /// The rooms held between [from] and [to], by whom only where the caller may read it.
  Future<List<RoomHold>> holds(String workspaceId, {required DateTime from, required DateTime to});

  /// Whom the caller may reserve for.
  Future<RoomReserveOptions> options(String workspaceId);

  /// Every room with whether it is free for [check], and why not.
  Future<List<RoomAvailability>> rooms(RoomCheck check);

  Future<RoomReservationAnswer> reserve(String workspaceId, {required String requestId, required RoomReserveRequest request});

  Future<RoomReservationAnswer> move(
    String workspaceId, {
    required String requestId,
    required String reservationId,
    required String roomId,
    required DateTime startsAt,
    required DateTime endsAt,
  });

  Future<RoomReservationAnswer> cancel(String workspaceId, {required String requestId, required String reservationId});

  /// What the caller's request [requestId] answered; null when the server never finished it.
  Future<RoomReservationAnswer?> outcome(String workspaceId, String requestId);
}
