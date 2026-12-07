// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- the booking port, its commands, and what the booking page reads: the next two weeks of sessions
// and the person's own bookings. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/clock.dart';
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../application/session_booking_commands.dart';
import '../data/supabase_session_booking.dart';
import '../domain/session_booking.dart';

/// How far ahead the booking page lists sessions.
const _daysAhead = 14;

/// Where bookings are read and made. The Demo overrides it.
final sessionBookingPortProvider = Provider<SessionBookingPort>(
  (ref) => SupabaseSessionBooking(ref.watch(selectedWorkspaceClientProvider)),
);

/// The commands of the booking page: one per port, so a lost answer is recovered with the same request id.
final sessionBookingCommandsProvider = Provider<SessionBookingCommands>(
  (ref) => SessionBookingCommands(ref.watch(sessionBookingPortProvider)),
);

/// The sessions of [workspaceId] starting in the next [_daysAhead] days.
final upcomingSessionsProvider = FutureProvider.autoDispose.family<List<BookableSession>, String>((ref, workspaceId) {
  final now = ref.watch(clockProvider).now();
  return ref
      .watch(sessionBookingPortProvider)
      .upcoming(workspaceId, from: now, to: now.add(const Duration(days: _daysAhead)));
});

/// The bookings of a member of a business.
final memberSessionBookingsProvider =
    FutureProvider.autoDispose.family<List<MySessionBooking>, ({String workspaceId, String memberId})>(
      (ref, key) => ref.watch(sessionBookingPortProvider).bookingsOf(key.workspaceId, key.memberId),
    );

/// #4689 -- the names of [workspaceId]'s practitioners who agreed to be shown, by id: the teacher column of Classes.
final sessionTeachersProvider = FutureProvider.autoDispose.family<Map<String, String>, String>(
  (ref, workspaceId) => ref.watch(sessionBookingPortProvider).teachers(workspaceId),
);
