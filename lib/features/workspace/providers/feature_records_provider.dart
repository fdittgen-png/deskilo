// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../data/supabase_feature_records.dart';
import '../domain/feature_records.dart';
import '../domain/workspace_feature.dart';
import 'workspace_providers.dart';

export '../domain/feature_records.dart' show FeatureRecordsReader;

/// Who says how many records of a function stay stored: the server, or the Demo from its own.
final featureRecordsReaderProvider = Provider<FeatureRecordsReader>(
  (ref) => SupabaseFeatureRecords(ref.watch(selectedWorkspaceClientProvider)),
);

/// How long a switch waits for the numbers before it asks without them.
const Duration _featureRecordsPatience = Duration(seconds: 2);

/// How many records of [features] the business [workspaceId] has stored: empty when there are none, null when that could
/// not be read in time. The switch goes on either way, so nothing is thrown.
Future<Map<WorkspaceFeature, int>?> readFeatureRecords(
  FeatureRecordsReader reader,
  String workspaceId,
  Iterable<WorkspaceFeature> features,
) async {
  final asked = features.toSet().intersection(featuresWithRecords);
  if (asked.isEmpty) return const {};
  try {
    return await reader.count(workspaceId, asked).timeout(_featureRecordsPatience);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'counting the records of a function failed', error: e, stackTrace: st);
    return null;
  }
}
