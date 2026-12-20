// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The studio's customers at the desk: the port the customers table reads through, and its read for the business open.
// The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../data/supabase_session_desk_customers.dart';
import '../domain/session_desk_customers.dart';

/// Where the desk's customers are read. The Demo overrides it.
final deskCustomersPortProvider = Provider<DeskCustomersPort>(
  (ref) => SupabaseDeskCustomers(ref.watch(selectedWorkspaceClientProvider)),
);

/// The customers of [workspaceId] the caller may read, scoped by the server.
final deskCustomersProvider = FutureProvider.autoDispose.family<DeskCustomers, String>(
  (ref, workspaceId) => ref.watch(deskCustomersPortProvider).read(workspaceId),
);
