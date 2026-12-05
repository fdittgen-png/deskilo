// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the repository of the business's rooms and practitioners, and the lists their editors read. The Demo
// overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/clock.dart';
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../application/session_resource_commands.dart';
import '../data/supabase_session_resources.dart';
import '../domain/session_resources.dart';

export '../data/in_memory_session_resources.dart' show InMemorySessionResources;
// #3632 -- what the Demo's book of bookings needs, through the one import the Demo makes of the sessions
export '../domain/session_booking.dart';
export '../domain/session_booking_refusal.dart' show SessionBookingRefusal;
export 'session_booking_providers.dart' show sessionBookingPortProvider;
export 'session_holding_providers.dart'; // #3633: what a person holds
export 'session_product_providers.dart'; // #3633: the products beside the rooms and practitioners

/// The repository of rooms and practitioners. The Demo overrides it.
final sessionResourceRepositoryProvider = Provider<SessionResourceRepository>(
  (ref) => SupabaseSessionResources(ref.watch(selectedWorkspaceClientProvider)),
);

/// The rooms of [workspaceId], retired ones included, by name.
final sessionRoomsProvider = FutureProvider.family<List<SessionRoom>, String>(
  (ref, workspaceId) => ref.watch(sessionResourceRepositoryProvider).rooms(workspaceId),
);

/// The practitioners of [workspaceId], retired ones included, by name.
final sessionPractitionersProvider = FutureProvider.family<List<SessionPractitioner>, String>(
  (ref, workspaceId) => ref.watch(sessionResourceRepositoryProvider).practitioners(workspaceId),
);

/// What the editors of rooms and practitioners do.
final sessionResourceCommandsProvider = Provider<SessionResourceCommands>(
  (ref) => SessionResourceCommands(ref.watch(sessionResourceRepositoryProvider), ref.watch(clockProvider)),
);
