// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a function was switched off since the page was opened, asked after the server refused a press.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/workspace_feature.dart';
import 'workspace_providers.dart';

/// Whether [feature] is off in the business as it is stored now: read again, because another person may have switched it
/// off since. False when it cannot be read.
Future<bool> featureIsOffNow(WidgetRef ref, WorkspaceFeature feature) async {
  ref.invalidate(myWorkspacesProvider);
  try {
    final on = await ref.read(enabledFeaturesProvider.future);
    return !on.contains(feature);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'the functions were not read again', error: e, stackTrace: st);
    return false;
  }
}
