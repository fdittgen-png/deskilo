// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the presentation process's levels, lowest first: each adds its features to the ones below it.
// Data only; the rules that read it are setup_level_rules.dart.
import '../setup_level.dart';
import '../workspace_feature.dart';

/// The presentation levels, lowest first.
const List<SetupLevel> presentationLevels = [
  SetupLevel('basic', features: {WorkspaceFeature.uniqueMonograms}),
  SetupLevel(
    'branded',
    features: {
      WorkspaceFeature.workspaceBranding,
      WorkspaceFeature.workspaceVocabulary,
    },
  ),
  SetupLevel(
    'public',
    features: {
      WorkspaceFeature.publicListings,
      WorkspaceFeature.spaceInquiries,
    },
  ),
];
