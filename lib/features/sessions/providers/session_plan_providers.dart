// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's draft: where it is kept (the server's change sets, 1092; the Demo overrides the
// port), the one command that changes it and publishes it, and the business's open draft.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../application/session_plan_commands.dart';
import '../data/supabase_session_change_sets.dart';
import '../domain/session_change_set.dart';

export '../data/in_memory_session_change_sets.dart' show InMemorySessionChangeSets;

/// Where the business's drafts are kept.
final sessionChangeSetPortProvider = Provider<SessionChangeSetPort>(
  (ref) => SupabaseSessionChangeSets(ref.watch(selectedWorkspaceClientProvider)),
);

/// The planner's command: one per app, so a publication whose answer was lost keeps its request id.
final sessionPlanCommandsProvider = Provider<SessionPlanCommands>(
  (ref) => SessionPlanCommands(ref.watch(sessionChangeSetPortProvider)),
);

/// The business's open draft; null when it has none.
final sessionPlanDraftProvider = FutureProvider.family<SessionChangeSet?, String>(
  (ref, workspaceId) => ref.watch(sessionChangeSetPortProvider).draft(workspaceId),
  name: 'sessionPlanDraftProvider',
);
