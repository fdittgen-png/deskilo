// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lists behind the figures on classes, for the business open. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../data/supabase_session_analysis_lists.dart';
import '../domain/session_analysis_lists.dart';
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';

/// Where the two lists are read.
final sessionAnalysisPortProvider = Provider<SessionAnalysisPort>(
  (ref) => SupabaseSessionAnalysis(ref.watch(selectedWorkspaceClientProvider)),
);

/// The classes of the coming days of a business; they name nobody.
final classesAheadProvider = FutureProvider.autoDispose.family<ClassesAhead, String>(
  (ref, workspaceId) => ref.watch(sessionAnalysisPortProvider).classesAhead(workspaceId),
  name: 'classesAheadProvider',
);

/// The passes of a business that end soon, each person named as a recording may show them.
final passesEndingProvider = FutureProvider.autoDispose.family<PassesEnding, String>(
  (ref, workspaceId) => shownWithClients(
    ref,
    ref.watch(sessionAnalysisPortProvider).passesEnding(workspaceId),
    recordingPassesEnding,
  ),
  name: 'passesEndingProvider',
);
