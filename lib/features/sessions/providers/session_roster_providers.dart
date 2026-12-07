// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 (studio S6) -- the roster port, its commands, and what the roster pages read: the sessions of a day and the people
// of one session. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider, workspaceContextProvider;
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

/// #4691 -- midnight of the business date [day] plus [days], on the business's own clock (the context's calendar; the
/// device's while it is read).
Future<DateTime> _midnight(Ref ref, DateTime day, int days) async {
  final calendar = (await ref.watch(workspaceContextProvider.future))?.calendar;
  return calendar?.at(day.year, day.month, day.day + days) ?? DateTime(day.year, day.month, day.day + days);
}

/// The sessions of [day] (a business date), from its midnight to the next: [mine] only those of the caller's
/// practitioner.
final rosterDayProvider = FutureProvider.autoDispose
    .family<
      List<RosterDaySession>,
      ({String workspaceId, DateTime day, bool mine})
    >(
      (ref, key) async => ref
          .watch(sessionRosterPortProvider)
          .day(
            key.workspaceId,
            from: await _midnight(ref, key.day, 0),
            to: await _midnight(ref, key.day, 1),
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
                from: await _midnight(ref, key.today, -6),
                to: await _midnight(ref, key.today, 7),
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
