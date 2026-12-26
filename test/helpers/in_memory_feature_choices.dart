// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/workspace/domain/feature_choice.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';

/// The record of the switches held in memory: who a test says chose them.
class InMemoryFeatureChoices implements FeatureChoicesReader {
  /// Answers with [kept]; nothing is known of any switch unless a test says so.
  InMemoryFeatureChoices([this.kept = const {}]);

  /// The last choice of each function.
  Map<WorkspaceFeature, FeatureChoice> kept;

  /// What the next reads fail with, when set.
  Exception? failure;

  /// How often it was asked.
  int reads = 0;

  @override
  Future<Map<WorkspaceFeature, FeatureChoice>> choices(String workspaceId) async {
    reads++;
    if (failure case final error?) throw error;
    return kept;
  }
}
