// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- the roster port, its commands, and what the roster pages read: the sessions of a day and the people
// of one session. The Demo overrides the port. #5255 -- the substitute requests beside it.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../core/trace/trace_logger.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider, workspaceContextProvider;
import '../../workspace/providers/workspace_providers.dart' show memberNamesProvider, myPermissionsProvider;
import '../application/business_cancel_commands.dart';
import '../application/roster_outbox.dart';
import '../application/session_roster_commands.dart';
import '../data/appointment_clients.dart';
import '../data/in_memory_business_cancel.dart';
import '../data/in_memory_session_roster.dart';
import '../data/in_memory_session_substitute.dart';
import '../data/prefs_roster_outbox_store.dart';
import '../data/supabase_business_cancel.dart';
import '../data/supabase_session_roster.dart';
import '../data/supabase_session_substitute.dart';
import '../domain/appointment_clients.dart';
import '../domain/business_cancel.dart';
import '../domain/roster_outbox.dart';
import '../domain/session_roster.dart';
import '../domain/session_substitute.dart';
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';

/// Where rosters are read and attendance is written. The Demo overrides it.
final sessionRosterPortProvider = Provider<SessionRosterPort>(
  (ref) => SupabaseSessionRoster(ref.watch(selectedWorkspaceClientProvider)),
);

/// #5255 -- where a practitioner asks for a substitute: the server, or in memory beside the Demo's rosters.
final sessionSubstitutePortProvider = Provider<SessionSubstitutePort>(
  (ref) => switch (ref.watch(sessionRosterPortProvider)) {
    final InMemorySessionRoster roster => InMemorySessionSubstitute(roster),
    _ => SupabaseSessionSubstitute(ref.watch(selectedWorkspaceClientProvider)),
  },
);

/// Where the business's cancel sheet reads its offer and cancels: the server, or in memory beside the Demo's rosters.
/// Tests put a server of their own here.
@visibleForTesting
final businessCancelPortProvider = Provider<BusinessCancelPort>(
  (ref) => switch (ref.watch(sessionRosterPortProvider)) {
    final InMemorySessionRoster roster => InMemoryBusinessCancel(roster),
    _ => SupabaseBusinessCancel(ref.watch(selectedWorkspaceClientProvider)),
  },
);

/// The commands of the business's cancel sheet: one per port, so a lost answer is recovered with the same request id.
final businessCancelCommandsProvider = Provider<BusinessCancelCommands>(
  (ref) => BusinessCancelCommands(ref.watch(businessCancelPortProvider)),
);

/// What the business's cancel sheet offers for one booking, read when the sheet opens.
final businessCancelOfferProvider = FutureProvider.autoDispose
    .family<BusinessCancelOffer, ({String workspaceId, String bookingId})>(
      (ref, key) => ref.watch(businessCancelPortProvider).offer(key.workspaceId, bookingId: key.bookingId),
      name: 'businessCancelOfferProvider',
    );

/// The commands of the roster pages: one per port, so a lost answer is recovered with the same request id.
final sessionRosterCommandsProvider = Provider<SessionRosterCommands>(
  (ref) => SessionRosterCommands(
    ref.watch(sessionRosterPortProvider),
    queue: RosterCommandQueue(owner: ref.watch(rosterOutboxOwnerProvider), keep: ref.watch(rosterOutboxProvider).queue),
  ),
);

/// #5254 -- where the roster's unsent commands are kept on the device. Tests keep them in memory.
@visibleForTesting
final rosterOutboxStoreProvider = Provider<RosterOutboxStore>((ref) => const PrefsRosterOutboxStore());

/// #5254 -- the owner of a business's queued roster commands: the installation and the signed-in account. Nobody until
/// the app wires it (`rosterOutboxOwnerFromApp`): the Demo and the tests then keep nothing.
final rosterOutboxOwnerProvider = Provider<RosterOutboxOwner? Function(String workspaceId)>((ref) => (_) => null);

/// #5254 -- the roster's queue of unsent commands, delivered through the roster port.
final rosterOutboxProvider = Provider<RosterOutbox>(
  (ref) => RosterOutbox(ref.watch(rosterOutboxStoreProvider), ref.watch(sessionRosterPortProvider)),
);

/// #5254 -- the signed-in owner's queued commands of one session, read after the roster (whose read delivers them).
final rosterOutboxEntriesProvider = FutureProvider.autoDispose
    .family<List<RosterOutboxEntry>, ({String workspaceId, String sessionId})>((ref, key) async {
      final owner = ref.watch(rosterOutboxOwnerProvider)(key.workspaceId);
      if (owner == null) return const [];
      final outbox = ref.watch(rosterOutboxProvider);
      try {
        await ref.watch(sessionRosterProvider(key).future);
      } on Object catch (e, st) {
        // the roster could not be read (offline): what is queued is still shown
        TraceLogger.instance.warn('sessions', 'the roster was not read; its queue is shown', error: e, stackTrace: st);
      }
      return [
        for (final e in await outbox.entries(owner))
          if (e.sessionId == key.sessionId) e,
      ];
    }, name: 'rosterOutboxEntriesProvider');

/// #5254 -- sends the owner's queued commands before the roster is read, so the roster shows what the server made of them.
Future<void> _deliverQueued(Ref ref, String workspaceId) async {
  final owner = ref.read(rosterOutboxOwnerProvider)(workspaceId);
  if (owner == null) return;
  try {
    await ref.read(rosterOutboxProvider).deliver(owner);
  } on Object catch (e, st) {
    // the queue on the device could not be read or written: the roster is read all the same
    TraceLogger.instance.warn('sessions', 'the roster queue could not be delivered', error: e, stackTrace: st);
  }
}

/// #4691 -- the midnights on the business's own clock (the context's calendar; the device's while there is none), each of
/// a business date plus a number of days.
Future<DateTime Function(DateTime day, int days)> _midnights(Ref ref) async {
  final calendar = await ref.watch(workspaceContextProvider.selectAsync((c) => c?.calendar));
  return (DateTime day, int days) =>
      calendar?.at(day.year, day.month, day.day + days) ?? DateTime(day.year, day.month, day.day + days);
}

/// The sessions of [day] (a business date), from its midnight to the next: [mine] only those the caller
/// leads, as teacher or organiser.
final rosterDayProvider = FutureProvider.autoDispose
    .family<
      List<RosterDaySession>,
      ({String workspaceId, DateTime day, bool mine})
    >(
      (ref, key) {
        final port = ref.watch(sessionRosterPortProvider);
        final read = _midnights(ref).then(
          (midnight) =>
              port.day(key.workspaceId, from: midnight(key.day, 0), to: midnight(key.day, 1), mine: key.mine),
        );
        return shownWithPractitioners(
          ref,
          key.workspaceId,
          read,
          (day, keys) => [for (final s in day) recordingRosterDay(s, keys)],
        );
      },
      name: 'rosterDayProvider',
    );

/// #4691 -- whether the caller gives classes of their own: any of theirs from six days before [today] (a business date)
/// to a week after it, inside the fortnight the server answers. Someone who gives none opens the roster on all of them.
final rosterTeachesProvider = FutureProvider.autoDispose
    .family<bool, ({String workspaceId, DateTime today})>(
      (ref, key) async {
        final port = ref.watch(sessionRosterPortProvider);
        final midnight = await _midnights(ref);
        final sessions = await port.day(key.workspaceId, from: midnight(key.today, -6), to: midnight(key.today, 7));
        return sessions.isNotEmpty;
      },
      name: 'rosterTeachesProvider',
    );

/// The people of one session.
final sessionRosterProvider = FutureProvider.autoDispose
    .family<SessionRoster, ({String workspaceId, String sessionId})>(
      (ref, key) {
        final port = ref.watch(sessionRosterPortProvider);
        final read = _deliverQueued(ref, key.workspaceId).then((_) => port.roster(key.workspaceId, key.sessionId));
        return shownWithPractitioners(ref, key.workspaceId, read, recordingRoster);
      },
      name: 'sessionRosterProvider',
    );

/// Where the clients of a day's appointments are read: the server, or the rosters kept in memory.
@visibleForTesting
final appointmentClientsPortProvider = Provider<AppointmentClientsPort>(
  (ref) => switch (ref.watch(sessionRosterPortProvider)) {
    SupabaseSessionRoster() => SupabaseAppointmentClients(ref.watch(selectedWorkspaceClientProvider)),
    final rosters => RosterAppointmentClients(rosters),
  },
);

/// The name of who comes to each appointment (one place, taken) of a day, by session, in one read for the whole day; it
/// is read again with the day. Empty for a reader who does not manage the services: the server tells them no bookings of
/// others, and nothing is asked.
final rosterDayClientsProvider = FutureProvider.autoDispose
    .family<Map<String, String>, ({String workspaceId, DateTime day, bool mine})>((ref, key) async {
      final mayRead = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageServices);
      if (!mayRead) return const {};
      final port = ref.watch(appointmentClientsPortProvider);
      // asked before the wait: the day may be left while it is read
      final namesRead = ref.watch(memberNamesProvider.future)..ignore();
      final taken = [
        for (final s in await ref.watch(rosterDayProvider(key).future))
          if (s.isAppointment && s.booked > 0) s.id,
      ];
      if (taken.isEmpty) return const {};
      final clients = await port.clientsOf(key.workspaceId, taken);
      final names = await namesRead;
      return {
        for (final MapEntry(key: session, value: client) in clients.entries)
          if (names[client.memberId] ?? client.name case final name? when name.isNotEmpty) session: name,
      };
    }, name: 'rosterDayClientsProvider');

/// Reads again, through [invalidate], who is in a class: the rosters, and the list of the day that counts the same people.
void refreshRosters(void Function(ProviderOrFamily provider) invalidate) =>
    <ProviderOrFamily>[sessionRosterProvider, rosterDayProvider].forEach(invalidate);
