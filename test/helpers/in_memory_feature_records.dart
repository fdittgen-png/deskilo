// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/workspace/domain/feature_records.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';

/// Numbers of records held in memory: what a test says a business has written with its functions.
class InMemoryFeatureRecords implements FeatureRecordsReader {
  /// Answers with [kept]; nothing is kept unless a test says so.
  InMemoryFeatureRecords([this.kept = const {}]);

  /// The number of records by function.
  Map<WorkspaceFeature, int> kept;

  /// What the next reads do instead of answering: fail, or never end.
  Future<Map<WorkspaceFeature, int>> Function()? instead;

  /// The functions asked about, one entry for each read.
  final List<Set<WorkspaceFeature>> asked = [];

  @override
  Future<Map<WorkspaceFeature, int>> count(String workspaceId, Set<WorkspaceFeature> features) async {
    asked.add(features);
    if (instead case final other?) return other();
    return {
      for (final feature in features)
        if ((kept[feature] ?? 0) > 0) feature: kept[feature]!,
    };
  }
}
