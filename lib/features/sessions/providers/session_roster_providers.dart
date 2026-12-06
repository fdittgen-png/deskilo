// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- the roster port, its commands, and what the roster pages read: the sessions of a day and the people
// of one session. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/workspace_time.dart';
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
            // #4691 -- the business's own day, from its midnight to the next.
            from: WorkspaceTime.at(key.day.year, key.day.month, key.day.day),
            to: WorkspaceTime.at(key.day.year, key.day.month, key.day.day + 1),
            mine: key.mine,
          ),
    );

/// #4691 -- whether the caller gives classes of their own: any of theirs from six days before [today] (a business date)
/// to a week after it, inside the fortnight the server answers. Someone who gives none opens the roster on all of them.
final rosterTeachesProvider = FutureProvider.autoDispose
    .family<bool, ({String workspaceId, DateTime today})>(
      (ref, key) async => (await ref
              .watch(sessionRosterPortProvider)
              .day(
                key.workspaceId,
                from: WorkspaceTime.at(key.today.year, key.today.month, key.today.day - 6),
                to: WorkspaceTime.at(key.today.year, key.today.month, key.today.day + 7),
              ))
          .isNotEmpty,
    );

/// The people of one session.
final sessionRosterProvider = FutureProvider.autoDispose
    .family<SessionRoster, ({String workspaceId, String sessionId})>(
      (ref, key) => ref
          .watch(sessionRosterPortProvider)
          .roster(key.workspaceId, key.sessionId),
    );
