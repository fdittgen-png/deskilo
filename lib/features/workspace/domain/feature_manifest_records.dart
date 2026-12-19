// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

/// The flags of what a business keeps about its customers, after the app's own menu, in display order.
const Map<WorkspaceFeature, FeatureManifestEntry> recordsFeatureManifest = {
  // #4182 — a customer's client record: notes in revisions that are never overwritten, the consents the customer gave,
  // read by a practitioner only around their appointments or by an explicit assignment, and every read recorded.
  // Asked for: off, no record is kept or read.
  WorkspaceFeature.clientRecords: FeatureManifestEntry(
    feature: WorkspaceFeature.clientRecords,
    surface: FeatureSurface.members,
    tier: FeatureTier.platform,
    defaultOn: false,
  ),
};
