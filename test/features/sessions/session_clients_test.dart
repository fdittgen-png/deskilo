// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 and #4356 -- the practitioner's clients: a client read as the server answers it (the name only, and when the
// caller last had them), who a command acts for (a client found, or a new one with a name only, nothing when neither),
// a walk-in booked and checked in in one step (a new client, someone already booked on their own place, a full session
// refused, a lost answer resent with the same request), an appointment booked for a client with the same recovery, and
// the two new refusals said in words.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/sessions/application/session_booking_commands.dart';
import 'package:deskilo/features/sessions/application/session_roster_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _now = DateTime.utc(2026, 12, 4, 10);
const _yoga = 'demo-roster-session-yoga';

InMemorySessionRoster _roster() {
  final seed = demoSessionRosters(_now);
  return InMemorySessionRoster(sessions: seed.sessions, mine: seed.mine, now: () => _now);
}

const _newAnna = NewClient(NewClientName(firstName: ' Anna ', lastName: 'Weber'));

class _Lost implements Exception {
  const _Lost();
}

/// A clients port whose first answers are lost on the way back: the server booked, the app never heard.
class _Clients implements SessionClientsPort {
  int drops = 1;
  final List<String> requestIds = [];

  @override
  Future<List<SessionClient>> find(String workspaceId, String query) async => const [];

  @override
  Future<List<AppointmentService>> options(String workspaceId) async => const [];

  @override
  Future<ClientAppointmentAnswer> bookForClient(String workspaceId, {required String requestId, required String serviceId,
      required String practitionerId, required DateTime startsAt, required ClientChoice client}) async {
    requestIds.add(requestId);
    if (drops > 0) {
      drops--;
      throw const _Lost();
    }
    return ClientAppointmentAnswer.fromJson({
      'booking_id': 'b-1', 'state': 'booked', 'session_id': 's-1', 'practitioner_id': practitionerId,
      'starts_at': startsAt.toIso8601String(), 'ends_at': startsAt.add(const Duration(hours: 1)).toIso8601String(),
      'member_id': 'm-new', 'client': client.display,
    });
  }
}

void main() {
  group('a client', () {
    test('is read with the name only, and when the caller last had them', () {
      final c = SessionClient.fromJson(const {'member_id': 'm-1', 'name': 'Camille Roux', 'last_with_me': '2026-11-20T09:00:00Z'});
      expect((c.memberId, c.name, c.lastWithMe), ('m-1', 'Camille Roux', DateTime.utc(2026, 11, 20, 9)));
      expect(SessionClient.fromJson(const {'member_id': 'm-2', 'name': 'Hugo'}).lastWithMe, isNull);
    });

    test('a command acts for the client chosen, else a new name, else nobody', () {
      const found = SessionClient(memberId: 'm-1', name: 'Camille Roux');
      const typed = NewClientName(firstName: 'Anna', lastName: '');
      expect(clientChoiceOf(chosen: found, typed: typed), isA<ExistingClient>());
      expect(clientChoiceOf(typed: typed)?.display, 'Anna');
      expect(clientChoiceOf(typed: const NewClientName(firstName: ' ', lastName: '')), isNull);
      expect(clientChoiceOf(), isNull);
    });

    test('a new name is sent trimmed, an empty part left out', () {
      expect(_newAnna.name.toJson(), {'first_name': 'Anna', 'last_name': 'Weber'});
      expect(const NewClientName(firstName: 'Anna', lastName: ' ').toJson(), {'first_name': 'Anna'});
      expect(_newAnna.display, 'Anna Weber');
    });
  });

  group('a walk-in', () {
    test('a new client is booked into the session and checked in at once', () async {
      final r = _roster();
      final outcome = await SessionRosterCommands(r).walkIn('ws', sessionId: _yoga, client: _newAnna);
      final answer = (outcome as RosterCommandDone).answer;
      expect(answer.state, RosterPlaceState.attended);
      final place = (await r.roster('ws', _yoga)).places.singleWhere((p) => p.bookingId == answer.bookingId);
      expect((place.person, place.state, place.path), ('Anna Weber', RosterPlaceState.attended, RosterCheckInPath.roster));
    });

    test('someone already booked is checked in on their own place, never booked twice', () async {
      final r = _roster();
      final before = (await r.roster('ws', _yoga)).places.length;
      final jade = (await r.roster('ws', _yoga)).places.singleWhere((p) => p.person == 'Jade Perrin');
      final outcome = await SessionRosterCommands(r).walkIn('ws', sessionId: _yoga,
          client: ExistingClient(SessionClient(memberId: jade.memberId, name: jade.person)));
      expect((outcome as RosterCommandDone).answer.bookingId, jade.bookingId);
      expect((await r.roster('ws', _yoga)).places.length, before);
    });

    test('a full session refuses the walk-in and adds nobody', () async {
      final r = _roster();
      final pilates = await r.roster('ws', 'demo-roster-session-pilates');
      final commands = SessionRosterCommands(r);
      for (var i = pilates.places.length; i < pilates.capacity; i++) {
        await commands.walkIn('ws', sessionId: pilates.sessionId,
            client: NewClient(NewClientName(firstName: 'Guest $i', lastName: '')));
      }
      final outcome = await commands.walkIn('ws', sessionId: pilates.sessionId, client: _newAnna);
      expect(outcome, isA<RosterCommandRefused>());
      expect((await r.roster('ws', pilates.sessionId)).places.length, pilates.capacity);
    });

    test('a closed attendance refuses a walk-in', () async {
      final r = _roster()..close(_yoga);
      expect(await SessionRosterCommands(r).walkIn('ws', sessionId: _yoga, client: _newAnna), isA<RosterCommandRefused>());
    });

    test('an answer lost on the way back is asked again with the same request: one person added', () async {
      final r = _roster();
      final before = (await r.roster('ws', _yoga)).places.length;
      var lost = true;
      final dropping = _DroppingWalkIn(r, () => lost);
      final viaDrop = SessionRosterCommands(dropping, isLost: (e) => e is _Lost);
      expect(await viaDrop.walkIn('ws', sessionId: _yoga, client: _newAnna), isA<RosterCommandLost>());
      lost = false;
      expect(await viaDrop.walkIn('ws', sessionId: _yoga, client: _newAnna), isA<RosterCommandDone>());
      expect(dropping.requestIds.toSet(), hasLength(1));
      expect((await r.roster('ws', _yoga)).places.length, before + 1);
      expect(viaDrop.awaitsAnswer('walk-in:$_yoga:${_newAnna.intent}'), isFalse);
    });
  });

  group('an appointment for a client', () {
    test('an answer lost is resent with the same request id, and the intent ends with the answer', () async {
      final clients = _Clients();
      final commands = SessionBookingCommands(_NoBooking(), clients: () => clients, isLost: (e) => e is _Lost);
      Future<SessionCommandOutcome> book() => commands.bookForClient('ws', serviceId: 'svc', practitionerId: 'p-emil',
          startsAt: DateTime.utc(2026, 12, 11, 14), client: _newAnna);
      expect(await book(), isA<SessionCommandLost>());
      final done = await book();
      expect((done as SessionCommandDone).answer.state, SessionBookingState.booked);
      expect(clients.requestIds.toSet(), hasLength(1));
    });
  });

  test('the refusals of booking for a client are said in words', () async {
    registerSessionRefusals();
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    String? words(String reason) =>
        knownRefusalText(l10n, PostgrestException(message: 'refused', code: DkCode.dko08, details: '{"reason": "$reason"}'));
    expect(words('own_only'), l10n.refusalSessionOwnOnly);
    expect(words('client_name'), l10n.refusalSessionClientName);
  });
}

/// The in-memory roster whose walk-in answer is lost while [lost] says so.
class _DroppingWalkIn implements SessionRosterPort {
  _DroppingWalkIn(this.inner, this.lost);

  final InMemorySessionRoster inner;
  final bool Function() lost;
  final List<String> requestIds = [];

  @override
  Future<RosterAnswer> walkIn(String w, {required String requestId, required String sessionId,
      required ClientChoice client}) async {
    requestIds.add(requestId);
    final answer = await inner.walkIn(w, requestId: requestId, sessionId: sessionId, client: client);
    if (lost()) throw const _Lost();
    return answer;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A booking port nobody calls here: the appointment for a client goes through the clients port.
class _NoBooking implements SessionBookingPort {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
