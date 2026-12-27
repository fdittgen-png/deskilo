// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 (studio S10) -- where a person's session notice choices are read and changed. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider;
import '../data/supabase_session_notice_choices.dart';
import '../domain/session_notice_choices.dart';

export '../data/in_memory_session_notice_choices.dart'
    show InMemorySessionNoticeChoices;
export '../domain/session_notice_choices.dart';

/// Where the choices are read and changed. The Demo overrides it.
final sessionNoticeChoicesPortProvider = Provider<SessionNoticeChoicesPort>(
  (ref) =>
      SupabaseSessionNoticeChoices(ref.watch(selectedWorkspaceClientProvider)),
);

/// The caller's choices in a business.
final sessionNoticeChoicesProvider = FutureProvider.autoDispose
    .family<List<SessionNoticeChoice>, String>(
      (ref, workspaceId) =>
          ref.watch(sessionNoticeChoicesPortProvider).choices(workspaceId),
      name: 'sessionNoticeChoicesProvider',
    );
