// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 and #4356 -- the practitioner's clients in memory, for the Demo and the tests, as the server answers them: found
// by name (the name only, and when the practitioner last had them; nobody for fewer than two letters), a new client kept
// with a name only once its appointment is booked (a refused booking leaves nobody behind), and an appointment booked
// for one through the appointments port given, under its rules. The same request answers the same appointment.
import '../../../core/text/collation.dart';
import '../domain/appointments.dart';
import '../domain/session_clients.dart';

/// The most clients one search answers, as the server does.
const int _found = 20;

class InMemorySessionClients implements SessionClientsPort {
  /// [appointments] books the appointment; [returning] the clients already known.
  InMemorySessionClients(this._appointments, {List<SessionClient> returning = const []}) {
    _clients.addAll(returning);
  }

  final AppointmentPort _appointments;
  final List<SessionClient> _clients = [];
  final Map<String, ClientAppointmentAnswer> _answers = {};

  /// The clients made here, by an appointment or by [add], in the order they came.
  final List<SessionClient> made = [];

  /// Keeps [client], made by a booking or a walk-in into a class, so that the search finds them.
  void add(SessionClient client) {
    made.add(client);
    _clients.add(client);
  }

  @override
  Future<List<SessionClient>> find(String workspaceId, String query) async {
    final q = foldForSearch(query.trim());
    if (q.length < clientSearchMinLength) return const [];
    return ([
      for (final c in _clients)
        if (foldForSearch(c.name).contains(q)) c,
    ]..sort((a, b) => compareNames(a.name, b.name)))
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
      NewClient() => 'client-${_clients.length + 1}',
    };
    final appointment = await _appointments.book(
      workspaceId,
      requestId: requestId,
      serviceId: serviceId,
      practitionerId: practitionerId,
      startsAt: startsAt,
      memberId: memberId,
    );
    if (client is NewClient) add(SessionClient(memberId: memberId, name: client.display));
    return _answers[requestId] =
        ClientAppointmentAnswer(appointment: appointment, memberId: memberId, client: client.display);
  }
}
