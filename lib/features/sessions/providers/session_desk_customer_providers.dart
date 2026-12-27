// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk: the port the customers table reads through, its read for the business open, and
// where the desk's tasks on a customer are sent. The Demo overrides the read.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../application/desk_task_commands.dart';
import '../data/supabase_session_desk_customers.dart';
import '../data/supabase_session_desk_tasks.dart';
import '../domain/session_desk_customers.dart';
import '../domain/session_desk_tasks.dart';
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';

/// Where the desk's customers are read. The Demo overrides it.
final deskCustomersPortProvider = Provider<DeskCustomersPort>(
  (ref) => SupabaseDeskCustomers(ref.watch(selectedWorkspaceClientProvider)),
);

/// The customers of [workspaceId] the caller may read, scoped by the server.
final deskCustomersProvider = FutureProvider.autoDispose.family<DeskCustomers, String>(
  (ref, workspaceId) =>
      shownWithClients(ref, ref.watch(deskCustomersPortProvider).read(workspaceId), recordingDeskCustomers),
  name: 'deskCustomersProvider',
);

/// Where the desk's tasks on a customer are sent. The Demo and the tests override it.
final deskTasksPortProvider = Provider<DeskTasksPort>(
  (ref) => SupabaseDeskTasks(ref.watch(selectedWorkspaceClientProvider)),
);

/// What sends the desk's tasks, keeping each intent's request id until it is answered.
final deskTaskCommandsProvider = Provider<DeskTaskCommands>(
  (ref) => DeskTaskCommands(ref.watch(deskTasksPortProvider)),
);
