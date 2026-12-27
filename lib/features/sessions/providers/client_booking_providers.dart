// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the desk books a client into a class, what it offers, and what adding somebody to a class does now. The Demo
// overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../application/client_booking_commands.dart';
import '../data/supabase_client_booking.dart';
import '../domain/client_booking.dart';
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';

/// Where a client is booked into a class.
final clientBookingPortProvider = Provider<ClientBookingPort>(
  (ref) => SupabaseClientBooking(ref.watch(selectedWorkspaceClientProvider)),
);

/// The desk's bookings for clients: one per port, so a lost answer is recovered with the same request id.
final clientBookingCommandsProvider = Provider<ClientBookingCommands>(
  (ref) => ClientBookingCommands(ref.watch(clientBookingPortProvider)),
);

/// The appointments and classes a business offers for a client.
final clientBookingOptionsProvider = FutureProvider.autoDispose.family<ClientBookingOptions, String>(
  (ref, workspaceId) => shownWithPractitioners(
    ref,
    workspaceId,
    ref.watch(clientBookingPortProvider).options(workspaceId),
    recordingBookingOptions,
  ),
  name: 'clientBookingOptionsProvider',
);

/// Which place is asked about: a class of a business, and the client; null for one not made yet.
typedef ClientPlaceKey = ({String workspaceId, String sessionId, String? memberId});

/// What adding the client to the class does now.
final clientPlaceProvider = FutureProvider.autoDispose.family<ClientPlace, ClientPlaceKey>(
  (ref, key) =>
      ref.watch(clientBookingPortProvider).place(key.workspaceId, sessionId: key.sessionId, memberId: key.memberId),
  name: 'clientPlaceProvider',
);
