// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the operations process's levels, lowest first: each adds its features to the ones below it.
// Data only; the rules that read it are setup_level_rules.dart.
import '../setup_level.dart';
import '../workspace_feature.dart';

/// The operations levels, lowest first.
const List<SetupLevel> operationsLevels = [
  SetupLevel(
    'basic',
    features: {
      WorkspaceFeature.formHelpHints,
      WorkspaceFeature.setupGuide,
      WorkspaceFeature.memberGettingStarted,
      WorkspaceFeature.uiAnimations,
      // #3610 — search and keys, beside the motion: how the app is used.
      WorkspaceFeature.quickSearch,
      WorkspaceFeature.regionalFormats,
      // #4004 — on from the first level: an owner who never makes an organisation sees nothing of it.
      WorkspaceFeature.organisation,
      WorkspaceFeature.businessesSummary, // #4621 — beside it: the summary of several businesses
      WorkspaceFeature.navigationStyle,
      WorkspaceFeature.memberAccountMenu,
      WorkspaceFeature.demoMode,
      WorkspaceFeature.documents,
      WorkspaceFeature.pdfExport,
      WorkspaceFeature.dataExport,
      WorkspaceFeature.dataReport,
      WorkspaceFeature.memberDataExport,
      WorkspaceFeature.privacyRecords, // #4534
    },
  ),
  SetupLevel(
    'insight',
    features: {
      WorkspaceFeature.workspaceOverview,
      WorkspaceFeature.decisionSurface,
      WorkspaceFeature.biReportDesigner,
      WorkspaceFeature.mainActivitiesOrder, // #4620 the main activity first
    },
  ),
  SetupLevel(
    'advanced',
    features: {
      WorkspaceFeature.environmentPairs,
      WorkspaceFeature.memberEnvironments,
      WorkspaceFeature.deployments,
      WorkspaceFeature.configurationTransfer,
      WorkspaceFeature.configurableSettings,
      WorkspaceFeature.multiSite, // a second address, with places or without
      WorkspaceFeature.workspaceLibrary,
      WorkspaceFeature.instanceWizard,
      WorkspaceFeature
          .performanceTraces, // #4731 form timings, for the operator
    },
  ),
];
