// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the repository of the business's rooms and practitioners. The Demo overrides it; the editors' lists come
// with the editors.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../data/supabase_session_resources.dart';
import '../domain/session_resources.dart';

export '../data/in_memory_session_resources.dart' show InMemorySessionResources;

/// The repository of rooms and practitioners. The Demo overrides it.
final sessionResourceRepositoryProvider = Provider<SessionResourceRepository>(
  (ref) => SupabaseSessionResources(ref.watch(selectedWorkspaceClientProvider)),
);
