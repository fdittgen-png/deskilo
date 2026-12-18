// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) and #4356 (studio S19) -- the practitioner's clients (1198): a client found by name, with the name
// only and when the caller last had them in a session; a new client with a name only (an accountless customer record:
// no sign-in, no subscription, no membership); and the port an appointment for a client is booked through. The server
// decides who may book for whom (a holder of bookOwnAppointments books only with their own practitioner): nothing here
// judges it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'appointments.dart';

/// The fewest letters a search for a client sends: fewer answer nobody (1198).
const int clientSearchMinLength = 2;

/// A client found by name: the name and, for a practitioner, when they last had them in a session. No balance, no record.
@immutable
class SessionClient {
  const SessionClient({required this.memberId, required this.name, this.lastWithMe});

  factory SessionClient.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_clients_v1');
    return SessionClient(
      memberId: r.string('member_id'),
      name: r.stringOr('name'),
      lastWithMe: r.dateTimeOrNull('last_with_me'),
    );
  }

  final String memberId;
  final String name;

  /// The start of the caller's last past session with this client; null when they had none.
  final DateTime? lastWithMe;
}

/// A new client's name: the first and the last name, trimmed.
@immutable
class NewClientName {
  const NewClientName({required this.firstName, required this.lastName});

  final String firstName;
  final String lastName;

  /// Nothing to name the client by.
  bool get isEmpty => firstName.trim().isEmpty && lastName.trim().isEmpty;

  /// The name as a person reads it.
  String get display => [firstName.trim(), lastName.trim()].where((p) => p.isNotEmpty).join(' ');

  /// As the commands send it (`p_client`).
  Map<String, String> toJson() => {
    if (firstName.trim().isNotEmpty) 'first_name': firstName.trim(),
    if (lastName.trim().isNotEmpty) 'last_name': lastName.trim(),
  };
}

/// Who a command acts for: a client found, or a new one with a name only.
sealed class ClientChoice {
  const ClientChoice();

  /// The name as the screen says it.
  String get display;

  /// The part of a command's intent that names the client: the same choice sent again is the same intent.
  String get intent;
}

final class ExistingClient extends ClientChoice {
  const ExistingClient(this.client);

  final SessionClient client;

  @override
  String get display => client.name;

  @override
  String get intent => 'member:${client.memberId}';
}

final class NewClient extends ClientChoice {
  const NewClient(this.name);

  final NewClientName name;

  @override
  String get display => name.display;

  @override
  String get intent => 'new:${name.firstName.trim()}|${name.lastName.trim()}';
}

/// The client a picker holds: [ClientChoice] when one is chosen or a new name typed; null when nothing names one.
ClientChoice? clientChoiceOf({SessionClient? chosen, NewClientName? typed}) => switch ((chosen, typed)) {
  (final c?, _) => ExistingClient(c),
  (null, final t?) when !t.isEmpty => NewClient(t),
  _ => null,
};

/// The server's answer to booking an appointment for a client: the appointment, and the client it was booked for (a new
/// one made by it, or the one chosen).
@immutable
class ClientAppointmentAnswer {
  const ClientAppointmentAnswer({required this.appointment, required this.memberId, required this.client});

  factory ClientAppointmentAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'appointment_book_for_client_v1');
    return ClientAppointmentAnswer(
      appointment: AppointmentAnswer.fromJson(json),
      memberId: r.string('member_id'),
      client: r.stringOr('client'),
    );
  }

  final AppointmentAnswer appointment;
  final String memberId;
  final String client;
}

/// Where clients are found and an appointment is booked for one: the server, or the Demo.
abstract interface class SessionClientsPort {
  /// The clients whose name holds [query] (at least [clientSearchMinLength] letters), at most twenty, by name.
  Future<List<SessionClient>> find(String workspaceId, String query);

  /// The services booked as appointments the caller may book for a client, each with the practitioners they may book
  /// with: their own, or every one for whoever books for any practitioner.
  Future<List<AppointmentService>> options(String workspaceId);

  /// Books the free time starting at [startsAt] of [serviceId] with [practitionerId] for [client].
  Future<ClientAppointmentAnswer> bookForClient(
    String workspaceId, {
    required String requestId,
    required String serviceId,
    required String practitionerId,
    required DateTime startsAt,
    required ClientChoice client,
  });
}
