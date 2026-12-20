// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The door check-in's port and commands, read by the wall tablet's door screen.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../core/settings/setting_defaults.g.dart';
import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../application/session_door_commands.dart';
import '../data/in_memory_session_door.dart';
import '../data/in_memory_session_roster.dart';
import '../data/supabase_session_door.dart';
import '../domain/session_door.dart';
import 'session_roster_providers.dart' show sessionRosterPortProvider;

/// Where the tablet at the door checks people in: the business's server, or in memory over the rosters when they are
/// kept in memory (the Demo), so a badge at the door checks in a place those rosters show. The in-memory window is
/// the settings' defaults: the Demo changes no setting. Tests override it with a door of their own.
@visibleForTesting
final sessionDoorPortProvider = Provider<SessionDoorPort>(
  (ref) => switch (ref.watch(sessionRosterPortProvider)) {
    final InMemorySessionRoster roster => InMemorySessionDoor(
      roster,
      memberOf: roster.badgeHolder ?? (_) => null,
      opensBefore: const Duration(
        minutes: SettingDefaults.sessionsCheckInOpensMinutes,
      ),
      closesAfter: const Duration(
        minutes: SettingDefaults.sessionsAttendanceCloseMinutes,
      ),
    ),
    _ => SupabaseSessionDoor(ref.watch(selectedWorkspaceClientProvider)),
  },
);

/// The door's commands, one per port, so a badge whose answer was lost is resent with the same request id.
final sessionDoorCommandsProvider = Provider<SessionDoorCommands>(
  (ref) => SessionDoorCommands(ref.watch(sessionDoorPortProvider)),
);
