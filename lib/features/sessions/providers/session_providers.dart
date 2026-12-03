// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and practitioners of the current business. The Demo overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/providers/credit_providers.dart' show moneyClientProvider;
import '../data/supabase_session_resources.dart';
import '../domain/session_resources.dart';

export '../data/in_memory_session_resources.dart' show InMemorySessionResources;

/// The repository of rooms and practitioners. The Demo overrides it.
final sessionResourceRepositoryProvider = Provider<SessionResourceRepository>(
  (ref) => SupabaseSessionResources(ref.watch(moneyClientProvider)),
);

/// Every room of [workspaceId], active and retired, by name.
final sessionRoomsProvider = FutureProvider.autoDispose.family<List<SessionRoom>, String>(
  (ref, workspaceId) => ref.watch(sessionResourceRepositoryProvider).rooms(workspaceId),
  retry: (_, _) => null,
);

/// Every practitioner of [workspaceId], active and retired, by name.
final sessionPractitionersProvider = FutureProvider.autoDispose.family<List<SessionPractitioner>, String>(
  (ref, workspaceId) => ref.watch(sessionResourceRepositoryProvider).practitioners(workspaceId),
  retry: (_, _) => null,
);
