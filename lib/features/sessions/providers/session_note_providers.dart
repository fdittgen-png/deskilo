// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5253 -- the session notes: where they are read and written (the server, or in memory beside the Demo's and the
// tests' rosters, under the caller's own rights), and the note of one session.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../../workspace/providers/workspace_core_providers.dart'
    show myPermissionsProvider;
import '../data/in_memory_session_note.dart';
import '../data/in_memory_session_roster.dart';
import '../data/supabase_session_note.dart';
import '../domain/session_note.dart';
import 'session_roster_providers.dart' show sessionRosterPortProvider;

/// The notes in-memory rosters start with: none but the Demo's, which overrides it.
final sessionNoteSeedProvider = Provider<Map<String, SessionNote>>(
  (ref) => const {},
);

/// Where session notes are read and written: the server, or in memory beside an in-memory roster.
final sessionNotePortProvider = Provider<SessionNotePort>(
  (ref) => switch (ref.watch(sessionRosterPortProvider)) {
    final InMemorySessionRoster roster => InMemorySessionNotes(
      roster,
      rights: ref.watch(myPermissionsProvider),
      notes: ref.watch(sessionNoteSeedProvider),
    ),
    _ => SupabaseSessionNote(ref.watch(selectedWorkspaceClientProvider)),
  },
);

/// The note of one session.
final sessionNoteProvider = FutureProvider.autoDispose
    .family<SessionNote, ({String workspaceId, String sessionId})>(
      (ref, key) => ref
          .watch(sessionNotePortProvider)
          .read(key.workspaceId, sessionId: key.sessionId),
      name: 'sessionNoteProvider',
    );
