// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../data/supabase_feature_choices.dart';
import '../domain/feature_choice.dart';
import '../domain/workspace_feature.dart';
import 'workspace_providers.dart';

export '../domain/feature_choice.dart' show FeatureChoicesReader;

/// Who says who chose the switches of a business: the server, or the Demo from its seed.
final featureChoicesReaderProvider = Provider<FeatureChoicesReader>(
  (ref) => SupabaseFeatureChoices(ref.watch(selectedWorkspaceClientProvider)),
);

/// Who chose each switch of the open business, read anew each time a detail is opened. Empty when it cannot be read: the
/// detail then says nothing about it, and the page works on.
final featureChoicesProvider = FutureProvider.autoDispose<Map<WorkspaceFeature, FeatureChoice>>((ref) async {
  final workspaceId = ref.watch(currentWorkspaceProvider.select((workspace) => workspace.value?.id));
  if (workspaceId == null) return const {};
  try {
    return await ref.watch(featureChoicesReaderProvider).choices(workspaceId);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'reading who chose the functions failed', error: e, stackTrace: st);
    return const {};
  }
}, name: 'featureChoicesProvider');
