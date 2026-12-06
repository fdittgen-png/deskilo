// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- the roster port, its commands, and what the roster pages read: the sessions of a day and the people
// of one session. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../application/session_roster_commands.dart';
import '../data/supabase_session_roster.dart';
import '../domain/session_roster.dart';

/// Where rosters are read and attendance is written. The Demo overrides it.
final sessionRosterPortProvider = Provider<SessionRosterPort>(
  (ref) => SupabaseSessionRoster(ref.watch(selectedWorkspaceClientProvider)),
);

/// The commands of the roster pages: one per port, so a lost answer is recovered with the same request id.
final sessionRosterCommandsProvider = Provider<SessionRosterCommands>(
  (ref) => SessionRosterCommands(ref.watch(sessionRosterPortProvider)),
);

/// The sessions of [day] (a business date): [mine] only those of the caller's practitioner.
final rosterDayProvider = FutureProvider.autoDispose
    .family<
      List<RosterDaySession>,
      ({String workspaceId, DateTime day, bool mine})
    >(
      (ref, key) => ref
          .watch(sessionRosterPortProvider)
          .day(
            key.workspaceId,
            from: key.day,
            to: DateTime(key.day.year, key.day.month, key.day.day + 1),
            mine: key.mine,
          ),
    );

/// The people of one session.
final sessionRosterProvider = FutureProvider.autoDispose
    .family<SessionRoster, ({String workspaceId, String sessionId})>(
      (ref, key) => ref
          .watch(sessionRosterPortProvider)
          .roster(key.workspaceId, key.sessionId),
    );
