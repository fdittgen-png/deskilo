// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk books a client into a class: what adding somebody does now (book, or check in as well; the waiting list; what
// pays, or what stays open), the answer of the booking, and the classes and appointments offered for a client. The server
// decides all of it: whether the check-in is open is its answer, never computed here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'appointments.dart';
import 'class_price.dart';
import 'session_booking.dart' show SessionBookingState;
import 'session_clients.dart';
import 'session_leaders.dart';

/// The pass or membership that pays for a class; [left] is what it holds before this booking, null for one without a
/// number.
@immutable
class ClientPayer {
  const ClientPayer({required this.name, this.left});

  final String name;
  final int? left;
}

/// What adding a client to a class does at this moment.
@immutable
class ClientPlace {
  const ClientPlace({
    required this.startsAt,
    required this.checkInOpensAt,
    required this.checkInOpen,
    required this.full,
    required this.waitingList,
    this.booked,
    this.price,
    this.paysWith,
    this.staysOpen = false,
  });

  /// Reads the server's answer. The price is there only for whoever books for anyone, and only for a class that costs
  /// something; one without its currency throws, so it is never read as free.
  factory ClientPlace.fromJson(String sessionId, Object? json) {
    final r = JsonReader.of(json, context: 'session_client_place_v1');
    final minor = r.intOrNull('price_minor');
    final vat = r.numOrNull('vat_percent');
    final payer = r.raw('pays_with');
    final state = r.stringOrNull('booked_state');
    return ClientPlace(
      startsAt: r.dateTime('starts_at'),
      checkInOpensAt: r.dateTime('check_in_opens_at'),
      checkInOpen: r.raw('check_in_open')! as bool,
      full: r.raw('full')! as bool,
      waitingList: r.boolOr('waiting_list', fallback: false),
      booked: state == null ? null : SessionBookingState.of(state),
      price: minor == null
          ? null
          : ClassPrice(
              sessionId: sessionId,
              priceMinor: minor,
              currency: r.string('currency'),
              vatCharged: vat != null,
              vatPercent: vat,
            ),
      paysWith: payer == null ? null : _payerOf(payer),
      staysOpen: r.boolOr('stays_open', fallback: false),
    );
  }

  static ClientPayer _payerOf(Object json) {
    final r = JsonReader.of(json, context: 'session_client_place_v1.pays_with');
    return ClientPayer(name: r.stringOr('name'), left: r.intOrNull('sessions_left'));
  }

  final DateTime startsAt;
  final DateTime checkInOpensAt;

  /// Adding somebody now also checks them in.
  final bool checkInOpen;
  final bool full;
  final bool waitingList;

  /// The place the client has in the class already; null when they have none.
  final SessionBookingState? booked;

  /// What the class costs; null for a free class, and for a reader who is not told.
  final ClassPrice? price;

  /// What pays for the class; null when nothing does.
  final ClientPayer? paysWith;

  /// A place nothing pays for is given and stays open; otherwise it is refused.
  final bool staysOpen;

  /// The same class for somebody a freed place is held for: that place counts as taken, and it is theirs.
  ClientPlace get held => ClientPlace(
    startsAt: startsAt,
    checkInOpensAt: checkInOpensAt,
    checkInOpen: checkInOpen,
    full: false,
    waitingList: waitingList,
    booked: booked,
    price: price,
    paysWith: paysWith,
    staysOpen: staysOpen,
  );

  /// The class costs something, nothing the client holds pays for it, and it may not stay open.
  bool get needsPayer => price != null && paysWith == null && !staysOpen;

  /// What adding the client does for a reader who [mayCheckIn] people or [mayBook] for anyone; null when nothing can be
  /// done, so that no button is offered that could only be refused.
  ClientPlaceAct? actFor({required bool mayBook, required bool mayCheckIn}) {
    if (booked != null) return null;
    // waiting takes nothing from what the client holds
    if (full) return waitingList && mayBook ? ClientPlaceAct.wait : null;
    if (needsPayer) return null;
    if (checkInOpen && mayCheckIn) return ClientPlaceAct.checkIn;
    return mayBook ? ClientPlaceAct.book : null;
  }
}

/// What the desk does with a client it adds to a class: a place, a place with the check-in, or a place in the waiting
/// list.
enum ClientPlaceAct { book, checkIn, wait }

/// The answer to a client booked into a class. [already] when they had a place, or waited for one, before.
@immutable
class ClientBookingAnswer {
  const ClientBookingAnswer({
    required this.bookingId,
    required this.state,
    required this.memberId,
    required this.person,
    this.waitingPosition,
    this.already = false,
    this.checkInOpen = false,
  });

  factory ClientBookingAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_book_for_client_v1');
    return ClientBookingAnswer(
      bookingId: r.string('booking_id'),
      state: SessionBookingState.of(r.stringOrNull('state')),
      memberId: r.string('member_id'),
      person: r.stringOr('person'),
      waitingPosition: r.intOrNull('waiting_position'),
      already: r.boolOr('already', fallback: false),
      checkInOpen: r.boolOr('check_in_open', fallback: false),
    );
  }

  final String bookingId;
  final SessionBookingState state;
  final String memberId;
  final String person;

  /// The place in the waiting list, from 1; null for a booked place.
  final int? waitingPosition;
  final bool already;

  /// The check-in opened meanwhile: the person can be checked in now.
  final bool checkInOpen;
}

/// One coming date of a class a client may be booked into.
@immutable
class ClientClassDate {
  const ClientClassDate({
    required this.sessionId,
    required this.startsAt,
    required this.endsAt,
    required this.practitioner,
    required this.capacity,
    required this.taken,
    this.leaders = const [],
  });

  final String sessionId;
  final DateTime startsAt;
  final DateTime endsAt;
  final String practitioner;
  final int capacity;
  final int taken;

  /// Who leads it, the lead first; empty from a server that names the [practitioner] alone.
  final List<SessionLeader> leaders;

  /// The names shown with the date, the lead first.
  List<String> get leaderNames => leaderNamesOf(leaders, lead: practitioner);
}

/// A class offered for clients, with its coming dates by start.
@immutable
class ClientClass {
  const ClientClass({required this.id, required this.name, required this.dates});

  factory ClientClass.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_book_for_client_options_v2.classes');
    return ClientClass(
      id: r.string('id'),
      name: r.stringOr('name'),
      dates: [
        for (final d in r.list('dates'))
          if (JsonReader.of(d, context: 'session_book_for_client_options_v2.dates') case final q)
            ClientClassDate(
              sessionId: q.string('session_id'),
              startsAt: q.dateTime('starts_at'),
              endsAt: q.dateTime('ends_at'),
              practitioner: q.stringOr('practitioner'),
              capacity: q.integer('capacity'),
              taken: q.integer('taken'),
              leaders: sessionLeadersOf(q),
            ),
      ],
    );
  }

  final String id;
  final String name;
  final List<ClientClassDate> dates;
}

/// What the caller may book for a client.
@immutable
class ClientBookingOptions {
  const ClientBookingOptions({this.appointments = const [], this.classes = const []});

  final List<AppointmentService> appointments;
  final List<ClientClass> classes;

  /// No service at all can be booked for a client.
  bool get isEmpty => appointments.isEmpty && classes.isEmpty;
}

/// Where the desk books a client into a class: the server, or the Demo.
abstract interface class ClientBookingPort {
  /// The appointments and the classes the caller may book for a client.
  Future<ClientBookingOptions> options(String workspaceId);

  /// What adding [memberId] to [sessionId] does now; null for a client not made yet, who holds nothing.
  Future<ClientPlace> place(String workspaceId, {required String sessionId, String? memberId});

  /// Books [client] into [sessionId] without checking them in; a full class puts them on its waiting list.
  Future<ClientBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required ClientChoice client,
  });
}
