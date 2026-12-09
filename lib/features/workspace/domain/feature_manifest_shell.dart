// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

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
  // #4735 — the person's own calendar: every date of every business they are connected to, in Me. The person's layer is
  // the installation's decision, read from the feature set the installation serves (as personalShell). On by default
  // (owner, 9 Dec): the platform owner can switch it off for the installation.
  WorkspaceFeature.meCalendar: FeatureManifestEntry(
    feature: WorkspaceFeature.meCalendar,
    surface: FeatureSurface.everywhere,
    tier: FeatureTier.platform,
    defaultOn: true,
    since: 1130,
  ),
};
