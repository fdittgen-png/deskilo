// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's booking of a client into a class in memory, for the Demo and the tests, over the rosters in memory and with
// the server's rules: a place is taken, or a waiting one on a full class with a waiting list; somebody booked already
// keeps their place; nothing is checked in; the same request answers the same booking.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/appointments.dart';
import '../domain/class_price.dart';
import '../domain/client_booking.dart';
import '../domain/session_booking.dart' show SessionBookingState;
import '../domain/session_booking_refusal.dart';
import '../domain/session_clients.dart';
import '../domain/session_roster.dart';
import 'in_memory_session_roster.dart';

/// The [ClientBookingPort] over [_roster].
class InMemoryClientBooking implements ClientBookingPort {
  /// [appointments] answers the appointments offered; [waitingList] whether a full class has one; [vatPercent] the VAT
  /// inside the prices, null where none is charged; [passName] what the passes held are called; [booksForAnyone]
  /// whether the reader does, and is told what pays.
  InMemoryClientBooking(
    this._roster, {
    this._appointments,
    this.waitingList = true,
    this.vatPercent,
    this.passName = '',
    this.booksForAnyone,
  });

  final InMemorySessionRoster _roster;
  final Future<List<AppointmentService>> Function(String workspaceId)? _appointments;
  final bool waitingList;
  final num? vatPercent;
  final String passName;
  final bool Function()? booksForAnyone;
  final Map<String, ClientBookingAnswer> _answers = {};

  /// Who waits for each class, first come first.
  final Map<String, List<ClientBookingAnswer>> _waiting = {};
  int _made = 0;

  bool get _any => booksForAnyone?.call() ?? true;

  SessionRoster _of(String sessionId) => switch (_roster.sessionOf(sessionId)) {
    final s? => s,
    null => throw const PostgrestException(message: 'refused', code: DkCode.dko14, details: '{"reason": "unknown"}'),
  };

  /// The booking [memberId] has in [session], waiting ones included; null when they have none.
  ClientBookingAnswer? _bookingOf(SessionRoster session, String? memberId) {
    if (memberId == null) return null;
    final place = session.places.where((p) => p.memberId == memberId).firstOrNull;
    if (place != null) {
      return ClientBookingAnswer(
        bookingId: place.bookingId,
        state: SessionBookingState.of(place.state.wire),
        memberId: memberId,
        person: place.person,
        already: true,
        checkInOpen: _roster.checkInOpen(session),
      );
    }
    final w = _waiting[session.sessionId]?.where((a) => a.memberId == memberId).firstOrNull;
    if (w == null) return null;
    return ClientBookingAnswer(
      bookingId: w.bookingId,
      state: w.state,
      memberId: memberId,
      person: w.person,
      waitingPosition: w.waitingPosition,
      already: true,
      checkInOpen: _roster.checkInOpen(session),
    );
  }

  @override
  Future<ClientBookingOptions> options(String workspaceId) async {
    final coming = [
      for (final s in _roster.sessions)
        if (_any && s.state == RosterSessionState.scheduled && s.startsAt.isAfter(_roster.now())) s,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final names = {for (final s in coming) s.service}.toList()..sort();
    return ClientBookingOptions(
      appointments: await _appointments?.call(workspaceId) ?? const [],
      classes: [
        for (final name in names)
          ClientClass(
            id: name,
            name: name,
            dates: [
              for (final s in coming)
                if (s.service == name)
                  ClientClassDate(
                    sessionId: s.sessionId,
                    startsAt: s.startsAt,
                    endsAt: s.endsAt,
                    practitioner: s.practitioner,
                    capacity: s.capacity,
                    taken: s.places.length,
                    leaders: s.leaders,
                  ),
            ],
          ),
      ],
    );
  }

  @override
  Future<ClientPlace> place(String workspaceId, {required String sessionId, String? memberId}) async {
    final s = _of(sessionId);
    final payments = _roster.payments;
    final price = _any ? payments?.priceOf(sessionId) ?? 0 : 0;
    final left = payments?.leftOf(memberId, sessionId: sessionId) ?? 0;
    return ClientPlace(
      startsAt: s.startsAt,
      checkInOpensAt: _roster.opensAt(s),
      checkInOpen: _roster.checkInOpen(s),
      full: s.places.length >= s.capacity,
      waitingList: waitingList,
      booked: _bookingOf(s, memberId)?.state,
      price: price == 0
          ? null
          : ClassPrice(
              sessionId: sessionId,
              priceMinor: price,
              currency: payments!.currency,
              vatCharged: vatPercent != null,
              vatPercent: vatPercent,
            ),
      paysWith: price == 0 || left == 0 ? null : ClientPayer(name: passName, left: left),
      staysOpen: price > 0,
    );
  }

  @override
  Future<ClientBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required ClientChoice client,
  }) async {
    if (_answers[requestId] case final a?) return a;
    if (!_any) throw const PostgrestException(message: 'refused', code: DkCode.dkn01);
    final s = _of(sessionId);
    if (client case NewClient(:final name) when name.isEmpty) {
      throw _refused(SessionBookingRefusal.clientName);
    }
    final known = switch (client) {
      ExistingClient(:final client) => client.memberId,
      NewClient() => null,
    };
    if (_bookingOf(s, known) case final had?) return _answers[requestId] = had;
    final full = s.places.length >= s.capacity && !s.heldFor.contains(known);
    // refused before the client is made, so that nobody is left behind
    if (full && !waitingList) throw _refused(SessionBookingRefusal.full);
    final n = ++_made;
    final memberId = known ?? 'desk-client-$n';
    final bookingId = 'desk-booking-$n';
    if (client is NewClient) _roster.onClientMade?.call(SessionClient(memberId: memberId, name: client.display));
    final queue = _waiting[sessionId] ??= [];
    if (!full) {
      _roster.bookPlace(sessionId, bookingId: bookingId, memberId: memberId, person: client.display);
    }
    final answer = ClientBookingAnswer(
      bookingId: bookingId,
      state: full ? SessionBookingState.waiting : SessionBookingState.booked,
      memberId: memberId,
      person: client.display,
      waitingPosition: full ? queue.length + 1 : null,
      checkInOpen: _roster.checkInOpen(s),
    );
    if (full) queue.add(answer);
    return _answers[requestId] = answer;
  }

  static PostgrestException _refused(SessionBookingRefusal reason) =>
      PostgrestException(message: 'refused', code: DkCode.dko08, details: '{"reason": "${reason.wire}"}');
}
