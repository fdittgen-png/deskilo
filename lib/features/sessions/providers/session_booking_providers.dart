// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- the booking port, its commands, and what the booking page reads: the sessions ahead and the
// person's own bookings. The Demo overrides the port. #4802 -- as far ahead as the timetable makes them.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/clock.dart';
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../../workspace/providers/workspace_core_providers.dart' show joinedRecordsProvider;
import '../application/appointment_reassign_commands.dart';
import '../application/session_booking_commands.dart';
import '../data/supabase_appointment_reassign.dart';
import '../data/supabase_appointments.dart';
import '../data/supabase_session_booking.dart';
import '../data/supabase_session_clients.dart';
import '../domain/appointment_reassign.dart';
import '../domain/appointments.dart';
import '../domain/session_booking.dart';
import '../domain/session_clients.dart';
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';
import 'session_resource_providers.dart' show sessionWeeksAheadProvider;

/// Where bookings are read and made. The Demo overrides it.
final sessionBookingPortProvider = Provider<SessionBookingPort>(
  (ref) => SupabaseSessionBooking(ref.watch(selectedWorkspaceClientProvider)),
);

/// The commands of the booking page: one per port, so a lost answer is recovered with the same request id.
final sessionBookingCommandsProvider = Provider<SessionBookingCommands>(
  (ref) => SessionBookingCommands(
    ref.watch(sessionBookingPortProvider),
    appointments: () => ref.read(appointmentPortProvider),
    clients: () => ref.read(sessionClientsPortProvider),
  ),
);

/// #3637 -- where appointments are read and booked. The Demo overrides it.
final appointmentPortProvider = Provider<AppointmentPort>(
  (ref) => SupabaseAppointments(ref.watch(selectedWorkspaceClientProvider), ref.watch(sessionBookingPortProvider)),
);

/// Where the desk's reassignment of an appointment is sent. The Demo overrides it.
final appointmentReassignPortProvider = Provider<AppointmentReassignPort>(
  (ref) => SupabaseAppointmentReassign(ref.watch(selectedWorkspaceClientProvider)),
);

/// What sends the desk's reassignments, keeping each intent's request id until it is answered.
final appointmentReassignCommandsProvider = Provider<AppointmentReassignCommands>(
  (ref) => AppointmentReassignCommands(ref.watch(appointmentReassignPortProvider)),
);

/// #3637 -- the services of [workspaceId] booked as appointments, with the practitioners the picker names.
final appointmentServicesProvider = FutureProvider.autoDispose.family<List<AppointmentService>, String>(
  (ref, workspaceId) => shownWithPractitioners(
    ref,
    workspaceId,
    ref.watch(appointmentPortProvider).services(workspaceId),
    (services, keys) => [for (final s in services) recordingAppointmentService(s, keys)],
  ),
  name: 'appointmentServicesProvider',
);

/// What free times are read by: the business, the service, the practitioner or anyone (null) and the business day.
typedef FreeTimesKey = ({String workspaceId, String serviceId, String? practitionerId, DateTime day});

/// #3637 -- the free times of a service on a day, for a practitioner or anyone (null).
final freeTimesProvider = FutureProvider.autoDispose
    .family<List<FreeTime>, FreeTimesKey>(
      (ref, key) => ref
          .watch(appointmentPortProvider)
          .freeTimes(key.workspaceId, serviceId: key.serviceId, practitionerId: key.practitionerId, day: key.day),
      name: 'freeTimesProvider',
    );

/// When the appointment booked or moved last starts; null while none was. The page of the sessions under the picker goes to
/// its day, whichever way the picker was opened.
final appointmentBookedAtProvider = NotifierProvider.autoDispose<AppointmentBookedAt, DateTime?>(
  AppointmentBookedAt.new,
  name: 'appointmentBookedAtProvider',
);

/// Keeps when the last appointment starts, told by the picker.
class AppointmentBookedAt extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  /// An appointment that starts at [startsAt] was booked, or moved there.
  void tell(DateTime startsAt) => state = startsAt;
}

/// #3635 #4356 -- where clients are found and an appointment is booked for one. The Demo overrides it.
final sessionClientsPortProvider = Provider<SessionClientsPort>(
  (ref) => SupabaseSessionClients(ref.watch(selectedWorkspaceClientProvider)),
);

/// #3635 #4356 -- the clients whose name holds [query]; none for fewer than [clientSearchMinLength] letters.
final sessionClientSearchProvider = FutureProvider.autoDispose.family<List<SessionClient>, ({String workspaceId, String query})>(
  (ref, key) async => key.query.trim().length < clientSearchMinLength
      ? const <SessionClient>[]
      : shownWithClients(
          ref,
          ref.watch(sessionClientsPortProvider).find(key.workspaceId, key.query.trim()),
          (found) => [for (final c in found) recordingClient(c)],
        ),
  name: 'sessionClientSearchProvider',
);

/// The sessions of [workspaceId] from now to the end of the weeks its timetable makes sessions ahead (#4802: a page of
/// two weeks hid the classes made for the weeks after).
final upcomingSessionsProvider = FutureProvider.autoDispose.family<List<BookableSession>, String>((ref, workspaceId) async {
  final now = ref.watch(clockProvider).now();
  // Asked before the wait: the page may be left while the weeks are read.
  final port = ref.watch(sessionBookingPortProvider);
  final weeks = await ref.watch(sessionWeeksAheadProvider(workspaceId).future);
  return port.upcoming(workspaceId, from: now, to: now.add(Duration(days: 7 * weeks)));
}, name: 'upcomingSessionsProvider');

/// The bookings of a member of a business, with those that stayed on the records joined into theirs.
final memberSessionBookingsProvider =
    FutureProvider.autoDispose.family<List<MySessionBooking>, ({String workspaceId, String memberId})>(
      (ref, key) async {
        final port = ref.watch(sessionBookingPortProvider);
        final joined = await ref.watch(joinedRecordsProvider.future);
        final lists = await Future.wait([
          for (final id in joined.recordsOf(key.memberId)) port.bookingsOf(key.workspaceId, id),
        ]);
        if (lists.length == 1) return lists.single;
        return [for (final list in lists) ...list]..sort(_lastBookedFirst);
      },
      name: 'memberSessionBookingsProvider',
    );

/// #4689 -- the names of [workspaceId]'s practitioners who agreed to be shown, by id: the teacher column of Classes.
final sessionTeachersProvider = FutureProvider.autoDispose.family<Map<String, SessionTeacher>, String>(
  (ref, workspaceId) => shownWithPractitioners(
    ref,
    workspaceId,
    ref.watch(sessionBookingPortProvider).teachers(workspaceId),
    recordingTeachers,
  ),
  name: 'sessionTeachersProvider',
);

/// The appointments of [workspaceId] starting in a period the desk shows (the instants it spans, half-open): the sessions
/// made for one person's appointment, read with the classes and kept apart from them, by start.
final appointmentSessionsProvider = FutureProvider.autoDispose
    .family<List<BookableSession>, ({String workspaceId, DateTime from, DateTime to})>((ref, key) async => [
      for (final s in await ref.watch(sessionBookingPortProvider).upcoming(key.workspaceId, from: key.from, to: key.to))
        if (s.appointment) s,
    ], name: 'appointmentSessionsProvider');

/// The order the server gives the bookings of one record: what was booked last comes first, a booking without a time last.
int _lastBookedFirst(MySessionBooking a, MySessionBooking b) => switch ((a.bookedAt, b.bookedAt)) {
  (final x?, final y?) => y.compareTo(x),
  (null, null) => 0,
  (null, _) => 1,
  _ => -1,
};
