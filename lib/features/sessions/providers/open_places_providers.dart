// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the open class places of a business are read, and what What needs you reads of them.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../data/in_memory_open_places.dart';
import '../data/in_memory_session_roster.dart';
import '../data/supabase_open_places.dart';
import '../domain/open_places.dart';
import 'session_roster_providers.dart';

export '../domain/open_places.dart';

/// Where the open places are read: the server, or in memory from the Demo's rosters. Tests put a port of their own here.
@visibleForTesting
final openPlacesPortProvider = Provider<OpenPlacesPort>(
  (ref) => switch (ref.watch(sessionRosterPortProvider)) {
    final InMemorySessionRoster roster => InMemoryOpenPlaces(roster),
    _ => SupabaseOpenPlaces(ref.watch(selectedWorkspaceClientProvider)),
  },
);

/// The open places of one business, by currency. Invalidated by whatever settles, adds or cancels a place on a roster.
final openPlacesProvider = FutureProvider.autoDispose
    .family<List<OpenPlaces>, String>(
      (ref, workspaceId) => ref.watch(openPlacesPortProvider).open(workspaceId),
      name: 'openPlacesProvider',
    );
