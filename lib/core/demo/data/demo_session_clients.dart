// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 and #4356 -- the Demo's clients of the reference studio, as the server answers them: found by name (the name
// only, and when the practitioner last had them), a new one kept with a name only, and an appointment booked for one
// through the Demo's appointments, under their rules (its free times, its deposit, the next free times of a time taken).
// The people on today's rosters are among them, under the same ids, so a walk-in of someone already booked is checked
// in on their own place.
import 'package:deskilo/features/sessions/providers/session_providers.dart';

import '../demo_clock.dart' show demoAt, demoDateOf;

/// The reference studio's returning clients: an id of today's rosters, a name, and how many days ago the practitioner
/// last had them (null: never).
const List<({String id, String name, int? daysAgo})> _returning = [
  (id: 'demo-roster-member-camille', name: 'Camille Roux', daysAgo: 12),
  (id: 'demo-roster-member-hugo', name: 'Hugo Lambert', daysAgo: 40),
  (id: 'demo-roster-member-jade', name: 'Jade Perrin', daysAgo: null),
  (id: 'demo-roster-member-louis', name: 'Louis Fabre', daysAgo: 5),
  (id: 'demo-roster-member-nina', name: 'Nina Garnier', daysAgo: null),
];

/// The most clients one search answers, as the server does.
const int _found = 20;

class DemoSessionClients implements SessionClientsPort {
  /// [appointments] books the appointment; [now] the Demo's clock.
  DemoSessionClients(this._appointments, DateTime Function() now) {
    final today = demoDateOf(now());
    for (final c in _returning) {
      _clients.add(SessionClient(
        memberId: c.id,
        name: c.name,
        lastWithMe: switch (c.daysAgo) {
          final d? => demoAt(today.year, today.month, today.day - d, 10),
          null => null,
        },
      ));
    }
  }

  final AppointmentPort _appointments;
  final List<SessionClient> _clients = [];
  final Map<String, ClientAppointmentAnswer> _answers = {};

  @override
  Future<List<SessionClient>> find(String workspaceId, String query) async {
    final q = query.trim().toLowerCase();
    if (q.length < clientSearchMinLength) return const [];
    return ([
      for (final c in _clients)
        if (c.name.toLowerCase().contains(q)) c,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())))
        .take(_found)
        .toList();
  }

  @override
  Future<List<AppointmentService>> options(String workspaceId) => _appointments.services(workspaceId);

  @override
  Future<ClientAppointmentAnswer> bookForClient(
    String workspaceId, {
    required String requestId,
    required String serviceId,
    required String practitionerId,
    required DateTime startsAt,
    required ClientChoice client,
  }) async {
    if (_answers[requestId] case final a?) return a;
    final memberId = switch (client) {
      ExistingClient(:final client) => client.memberId,
      NewClient() => 'demo-client-${_clients.length + 1}',
    };
    final appointment = await _appointments.book(
      workspaceId,
      requestId: requestId,
      serviceId: serviceId,
      practitionerId: practitionerId,
      startsAt: startsAt,
      memberId: memberId,
    );
    // a new client is kept once the appointment is booked: a refused booking leaves nobody behind
    if (client is NewClient) _clients.add(SessionClient(memberId: memberId, name: client.display));
    return _answers[requestId] =
        ClientAppointmentAnswer(appointment: appointment, memberId: memberId, client: client.display);
  }
}
