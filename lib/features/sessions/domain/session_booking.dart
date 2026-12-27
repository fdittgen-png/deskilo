// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- what a person books: the sessions to come with their places, their own bookings, the answer of a
// booking or a cancellation (1078), and the port the app, the kiosk and the Demo answer it through. The server decides
// every rule; nothing here judges a booking.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'session_join_requests.dart' show SessionJoinMode;
import 'session_leaders.dart';

/// The state of one booking (1065, 1078). [unknown] answers a state this app does not know.
enum SessionBookingState {
  booked('booked'),
  waiting('waiting'),
  offered('offered'),
  held('held'),
  cancelled('cancelled'),
  // #3634 -- the two states attendance writes (1097), read in the person's own list.
  attended('attended'),
  noShow('no_show'),
  unknown('');

  const SessionBookingState(this.wire);

  final String wire;

  static SessionBookingState of(String? wire) =>
      values.where((s) => s != unknown && s.wire == wire).firstOrNull ?? unknown;

  /// The booking holds a place (or a place is held for the person).
  bool get holdsPlace => this == booked || this == held || this == offered;

  /// #3634 -- a place the person holds in the session: it is theirs to turn up to (a commitment in Me).
  bool get confirmed => this == booked || this == held || this == attended;

  /// #3634 -- a place the person waits for or is offered: its own row, never a commitment.
  bool get waits => this == waiting || this == offered;
}

/// A session to come, as the booking page lists it.
@immutable
class BookableSession {
  const BookableSession({
    required this.id,
    required this.serviceName,
    required this.startsAt,
    required this.endsAt,
    required this.capacity,
    this.taken = 0,
    this.waiting = 0,
    this.priced = false,
    this.courseSeriesId,
    this.roomName = '',
    this.practitionerId = '',
    this.serviceId = '',
    this.level = '',
    this.appointment = false,
    this.join,
    this.leaders = const [],
  });

  final String id;
  final String serviceName;

  /// Who leads it in their order, by id: the names are read apart ([SessionBookingPort.teachers]). Empty from a server that
  /// knows [practitionerId] alone.
  final List<SessionLeader> leaders;

  /// How the session is joined where it or its service says so (the session's own way first); null follows the
  /// business. Read with the classes on request off too, where every class is booked whatever it says.
  final SessionJoinMode? join;

  /// #3637 -- a session made for one person's appointment (origin `appointment`): it is moved, not only cancelled.
  final bool appointment;

  /// #3634 -- the service it is a session of and the service's level ('' when it names none): Classes filters by them.
  final String serviceId;
  final String level;
  final DateTime startsAt;
  final DateTime endsAt;
  final int capacity;

  /// Places held by bookings, and people on the waiting list (`session_places_v1`).
  final int taken;
  final int waiting;

  /// A use of a session pass pays for it.
  final bool priced;

  /// Set when the session belongs to a course, booked whole.
  final String? courseSeriesId;

  /// #4689 -- where it is held (empty online), and who gives it: named on Classes only when they agreed to be shown
  /// ([SessionBookingPort.teachers]).
  final String roomName;
  final String practitionerId;

  int get placesLeft => capacity - taken < 0 ? 0 : capacity - taken;

  /// The same session with [taken] places and [waiting] people, and [priced] as it is unless a new price is said.
  BookableSession withPlaces({required int taken, required int waiting, bool? priced}) => BookableSession(
    id: id,
    serviceName: serviceName,
    startsAt: startsAt,
    endsAt: endsAt,
    capacity: capacity,
    taken: taken,
    waiting: waiting,
    priced: priced ?? this.priced,
    courseSeriesId: courseSeriesId,
    roomName: roomName,
    practitionerId: practitionerId,
    serviceId: serviceId,
    level: level,
    appointment: appointment,
    join: join,
    leaders: leaders,
  );

  /// Who teaches it, by id: whom Classes finds it under. An organiser is not one.
  List<String> get teacherIds =>
      leaders.isEmpty ? [practitionerId] : [for (final l in leaders) if (l.teaches) l.practitionerId];
}

/// One booking of the person.
@immutable
class MySessionBooking {
  const MySessionBooking({
    required this.id,
    required this.sessionId,
    required this.state,
    this.waitingPosition,
    this.cancelDeadline,
    this.offeredUntil,
    this.cancelledLate = false,
    this.bookedAt,
  });

  factory MySessionBooking.fromRow(Map<String, Object?> row) {
    final r = JsonReader.of(row, context: 'session_bookings');
    return MySessionBooking(
      id: r.string('id'),
      sessionId: r.string('session_id'),
      state: SessionBookingState.of(r.stringOrNull('state')),
      waitingPosition: r.intOrNull('waiting_position'),
      cancelDeadline: r.dateTimeOrNull('cancel_deadline'),
      offeredUntil: r.dateTimeOrNull('offered_until'),
      cancelledLate: r.boolOr('cancelled_late', fallback: false),
      bookedAt: r.dateTimeOrNull('created_datetime'),
    );
  }

  final String id;
  final String sessionId;
  final SessionBookingState state;
  final int? waitingPosition;

  /// Until when a cancellation is in time, as the rule the booking was made under said.
  final DateTime? cancelDeadline;

  /// Until when a place held for the person waits for them.
  final DateTime? offeredUntil;
  final bool cancelledLate;

  /// When it was booked; null where the source does not say.
  final DateTime? bookedAt;

  /// A cancellation now is late: what paid stays spent where the rule says so.
  bool lateAt(DateTime now) => state == SessionBookingState.booked && cancelDeadline != null && now.isAfter(cancelDeadline!);
}

/// The server's answer to a booking or a cancellation. [replayed] when the same request was answered before.
@immutable
class SessionBookingAnswer {
  const SessionBookingAnswer({
    required this.bookingId,
    required this.state,
    this.waitingPosition,
    this.late = false,
    this.replayed = false,
    this.heldUntil,
    this.cancelDeadline,
    this.deposit,
  });

  factory SessionBookingAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_booking_answer');
    return SessionBookingAnswer(
      bookingId: r.string('booking_id'),
      state: SessionBookingState.of(r.stringOrNull('state')),
      waitingPosition: r.intOrNull('waiting_position'),
      late: r.boolOr('late', fallback: false),
      replayed: r.boolOr('replayed', fallback: false),
      heldUntil: r.dateTimeOrNull('held_until'),
      cancelDeadline: r.dateTimeOrNull('cancel_deadline'),
      deposit: switch (r.objectOrNull('deposit')) {
        final d? => DepositDue(
          invoiceId: d.string('invoice_id'),
          number: d.stringOr('number'),
          amountMinor: d.intOrNull('amount_minor') ?? 0,
          currency: d.stringOr('currency'),
        ),
        null => null,
      },
    );
  }

  final String bookingId;
  final SessionBookingState state;
  final int? waitingPosition;
  final bool late;
  final bool replayed;

  /// #3637 -- until when an appointment that asks a deposit is held while it is paid; null for any other booking.
  final DateTime? heldUntil;

  /// Until when the place just booked is cancelled in time; null where the business sets no deadline.
  final DateTime? cancelDeadline;

  /// #3637 -- the deposit invoice to pay for a held appointment.
  final DepositDue? deposit;
}

/// #3637 -- the deposit invoice of a held appointment: paid in full while the time is held, the appointment is
/// confirmed; otherwise the time is freed and the invoice credited.
@immutable
class DepositDue {
  const DepositDue({required this.invoiceId, required this.number, required this.amountMinor, required this.currency});

  final String invoiceId;
  final String number;
  final int amountMinor;
  final String currency;
}

/// Who gives a class: the name, and whether they [agreed] to be shown to everybody.
@immutable
class SessionTeacher {
  const SessionTeacher({required this.name, this.agreed = true});

  final String name;
  final bool agreed;
}

/// Where bookings are read and made: the server, or the Demo.
abstract interface class SessionBookingPort {
  /// The scheduled sessions of [workspaceId] starting in [from] .. [to], with their places, by start.
  Future<List<BookableSession>> upcoming(String workspaceId, {required DateTime from, required DateTime to});

  /// The business's practitioners by id (`session_teachers_v1`): every one for the desk, and for anybody else only
  /// those who agreed to be shown.
  Future<Map<String, SessionTeacher>> teachers(String workspaceId);

  /// The bookings of [memberId] (every state), newest session first.
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId);

  /// Books a place for [memberId], or the waiting list where the session is full and keeps one.
  Future<SessionBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String memberId,
  });

  /// Cancels [bookingId]; a place it frees goes to the first person waiting.
  Future<SessionBookingAnswer> cancel(String workspaceId, {required String requestId, required String bookingId});

  /// Moves the place [bookingId] to [sessionId], another date of the same class, in one step (`session_move_booking_v1`):
  /// the answer is the booking of the new date.
  Future<SessionBookingAnswer> move(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required String sessionId,
  });

  /// #3635 -- the person checks themselves in to their own [bookingId], inside the window the business opens for it
  /// (`session_check_in_me_v1`, 1097); the answer's state is attended.
  Future<SessionBookingAnswer> checkIn(String workspaceId, {required String requestId, required String bookingId});
}
