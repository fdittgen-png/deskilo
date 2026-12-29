// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

export 'feature_manifest_records.dart';
export 'feature_manifest_sessions.dart';

/// #4620, #4735 — the flags of the app's own menu and of the person's own layer, after the organisation's, in
/// display order.
const Map<WorkspaceFeature, FeatureManifestEntry> shellFeatureManifest = {
  // #4620 — the business chooses which main activity opens the menu and the
  // bar for its staff and for its members (two settings). Asked for: off,
  // each role keeps its own order.
  WorkspaceFeature.mainActivitiesOrder: FeatureManifestEntry(
    feature: WorkspaceFeature.mainActivitiesOrder,
    surface: FeatureSurface.everywhere,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
  // The owner of a test business chooses the date and time it stands on, goes on day by day with the jobs of each day,
  // and goes back to real time. A business that ever had a chosen date stays a test business. Asked for.
  WorkspaceFeature.systemDate: FeatureManifestEntry(
    feature: WorkspaceFeature.systemDate,
    surface: FeatureSurface.settings,
    tier: FeatureTier.platform,
    defaultOn: false,
    since: 1521,
  ),
};
