// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Requests to join a class: the port and its commands, the person's own requests, the requests a decider reads, a
// session's own way to join, and the business's settings the screens show (its way to join, the message's length).
// The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/setting_defaults.g.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../../workspace/providers/settings_providers.dart'
    show settingsSetProvider;
import '../../workspace/providers/workspace_providers.dart'
    show enabledFeaturesSyncProvider;
import '../application/session_join_request_commands.dart';
import '../data/supabase_session_join_requests.dart';
import '../domain/session_join_requests.dart';
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';

/// Where requests are read and sent. The Demo overrides it.
final sessionJoinRequestPortProvider = Provider<SessionJoinRequestPort>(
  (ref) =>
      SupabaseSessionJoinRequests(ref.watch(selectedWorkspaceClientProvider)),
);

/// The commands on requests: one per port, so a lost answer is recovered with the same request id.
final sessionJoinRequestCommandsProvider = Provider<SessionJoinRequestCommands>(
  (ref) =>
      SessionJoinRequestCommands(ref.watch(sessionJoinRequestPortProvider)),
);

/// Whether the classes on request are on in the business the app works in.
final sessionRequestsOnProvider = Provider<bool>(
  (ref) => ref
      .watch(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.sessionRequests),
);

/// The caller's own requests for classes to come in [workspaceId]; none while the feature is off.
final myJoinRequestsProvider = FutureProvider.autoDispose
    .family<List<JoinRequest>, String>((ref, workspaceId) async {
      if (!ref.watch(sessionRequestsOnProvider)) return const [];
      return shownWithClients(
        ref,
        ref.watch(sessionJoinRequestPortProvider).mine(workspaceId),
        (mine) => [for (final r in mine) recordingJoinRequest(r)],
      );
    }, name: 'myJoinRequestsProvider');

/// The waiting requests the caller may decide, of one session or (null) of every session; none while the feature is
/// off.
final waitingJoinRequestsProvider = FutureProvider.autoDispose
    .family<List<JoinRequest>, ({String workspaceId, String? sessionId})>((
      ref,
      key,
    ) async {
      if (!ref.watch(sessionRequestsOnProvider)) return const [];
      return shownWithClients(
        ref,
        ref
            .watch(sessionJoinRequestPortProvider)
            .waiting(key.workspaceId, sessionId: key.sessionId),
        (waiting) => [for (final r in waiting) recordingJoinRequest(r)],
      );
    }, name: 'waitingJoinRequestsProvider');

/// A session's own way to join and its service's.
final sessionJoinChoiceProvider = FutureProvider.autoDispose
    .family<SessionJoinChoice, ({String workspaceId, String sessionId})>(
      (ref, key) => ref
          .watch(sessionJoinRequestPortProvider)
          .joinModeOf(key.workspaceId, key.sessionId),
      name: 'sessionJoinChoiceProvider',
    );

/// What the screens show of the business's request settings: its own way to join and the longest message a request
/// may carry (0: none).
typedef SessionJoinSettings = ({SessionJoinMode business, int messageMax});

/// The request settings of [workspaceId]; their defaults until they are read.
final sessionJoinSettingsProvider = Provider.autoDispose
    .family<SessionJoinSettings, String>((ref, workspaceId) {
      final effective =
          ref.watch(settingsSetProvider(workspaceId)).value?.effective ??
          const {};
      final mode = effective['sessions.join_mode'];
      final max = effective['sessions.request_message_max'];
      return (
        business:
            SessionJoinMode.of(mode is String ? mode : null) ??
            SessionJoinMode.of(SettingDefaults.sessionsJoinMode)!,
        messageMax: max is num
            ? max.toInt()
            : int.tryParse('${max ?? ''}') ??
                  SettingDefaults.sessionsRequestMessageMax,
      );
    });
