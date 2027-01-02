// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The clients of a day's appointments: on the server the bookings of all of them in one read, through the rows whoever
// manages the services may read; in memory, and in the Demo, from the rosters kept there.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/retry.dart';
import '../domain/appointment_clients.dart';
import '../domain/session_roster.dart';
import 'supabase_session_booking.dart' show sessionBookingsTable;

/// The most bookings read for one day: one for each appointment, far more than a business gives in a day.
const _dayCap = 500;

/// Reads the bookings that hold a place, those of every appointment asked for together.
class SupabaseAppointmentClients implements AppointmentClientsPort {
  SupabaseAppointmentClients(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<String, AppointmentClient>> clientsOf(String workspaceId, List<String> sessionIds) async {
    final rows = await retryTransient(
      'session_appointment_clients',
      // consumer-contract: session_bookings
      () => _client
          .from(sessionBookingsTable)
          .select('session_id, member_id')
          .eq('workspace_id', workspaceId)
          .inFilter('session_id', sessionIds)
          .inFilter('state', [
            for (final s in RosterPlaceState.values)
              if (s != RosterPlaceState.unknown) s.wire,
          ])
          .limit(_dayCap),
    );
    return {
      for (final r in [for (final row in rows) JsonReader.of(row, context: sessionBookingsTable)])
        r.string('session_id'): (memberId: r.string('member_id'), name: null),
    };
  }
}

/// Reads them from rosters that are kept in memory.
class RosterAppointmentClients implements AppointmentClientsPort {
  RosterAppointmentClients(this._rosters);

  final SessionRosterPort _rosters;

  @override
  Future<Map<String, AppointmentClient>> clientsOf(String workspaceId, List<String> sessionIds) async => {
    for (final id in sessionIds)
      if ((await _rosters.roster(workspaceId, id)).places.firstOrNull case final place?)
        id: (memberId: place.memberId, name: place.person),
  };
}
