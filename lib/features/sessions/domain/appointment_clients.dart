// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who comes to the appointments of a day, read once for all of them: the list of the day holds how many are booked, not who.

/// Who holds the one place of an appointment: their record, and their name where the answer carries it.
typedef AppointmentClient = ({String memberId, String? name});

/// Where the clients of a day's appointments are read: the server, or the rosters kept in memory.
abstract interface class AppointmentClientsPort {
  /// The client of each of [sessionIds], by session: appointments of one place. One that nobody holds is left out.
  Future<Map<String, AppointmentClient>> clientsOf(String workspaceId, List<String> sessionIds);
}
