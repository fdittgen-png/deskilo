// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the community process's levels, lowest first: each adds its features to the ones below it.
// Data only; the rules that read it are setup_level_rules.dart.
import '../setup_level.dart';
import '../workspace_feature.dart';

/// The community levels, lowest first.
const List<SetupLevel> communityLevels = [
  SetupLevel(
    'basic',
    features: {
      WorkspaceFeature.membersDirectory,
      WorkspaceFeature.roleManagement,
      WorkspaceFeature.roleAssignment,
      WorkspaceFeature.personalInfo,
      WorkspaceFeature.memberPage,
      WorkspaceFeature.calendarTab,
      WorkspaceFeature.calendarHub,
      WorkspaceFeature.calendarViews,
      WorkspaceFeature.memberNotifications,
      WorkspaceFeature.notificationGrouping,
      WorkspaceFeature.pushNotifications,
      WorkspaceFeature.messagesHub,
      WorkspaceFeature.richMessageRefs,
      WorkspaceFeature.messageGestures,
      WorkspaceFeature.messageForwarding,
      WorkspaceFeature.messageMentions,
      WorkspaceFeature.captureProtection,
      WorkspaceFeature.eventsTab,
      WorkspaceFeature.deletionRequests,
    },
  ),
  SetupLevel(
    'organised',
    features: {
      WorkspaceFeature.coOwner,
      WorkspaceFeature.customRoles,
      WorkspaceFeature.customFields,
      WorkspaceFeature.managedProfiles,
      WorkspaceFeature.managedProfileAccess,
      WorkspaceFeature.memberOrigin,
      WorkspaceFeature.validationScopes,
      WorkspaceFeature.validationChain,
      WorkspaceFeature.calendarValidations,
      WorkspaceFeature.whatsappIntegration,
      WorkspaceFeature.clientRecords, // #4182 a customer's client record, kept and read under its own rights
      WorkspaceFeature.memberAbsences,
      WorkspaceFeature.employees, // who is employed since when and on what terms, under the two rights over pay
    },
  ),
];
