// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with a workspace's features and roles, as the steps the
// screens report (core/observe/). Kept are which permission was switched for
// which built-in role, whether a role was created, edited or renamed, given or
// taken back. Never a role's own name (somebody typed it) and never a member.
// The names are written into kept recordings and guides: one is never changed,
// and a new one is added here, beside the screens that report it.
import 'package:deskilo_task_recording/action_catalogue.dart';
import 'package:meta/meta.dart';

import '../../../core/observe/task_ids.dart';
import 'workspace_feature_keys.dart';

/// Where a workspace is set up.
abstract final class WorkspaceSurfaces {
  static const features = 'workspace.features';
  static const roles = 'workspace.roles';
}

/// What a person does there.
abstract final class WorkspaceActions {
  static const switchFeature = 'workspace.switch_feature';
  static const declineOptIn = 'workspace.decline_opt_in';
  static const togglePermission = 'workspace.toggle_permission';
  static const saveRole = 'workspace.save_role';
  static const giveRole = 'workspace.give_role';
  static const cancelRoleEdit = 'workspace.cancel_role_edit';
}

/// The permission keys (WorkspacePermission.wireName), pinned to the enum
/// by test/features/task_recorder/admin_journey_test.dart.
@visibleForTesting
const Set<String> workspacePermissionKeys = {
  'manageRoles',
  'manageMembers',
  'manageValidation',
  'workspaceSettings',
  'issueInvoices',
  'viewFinances',
  'manageDocuments',
  'manageServices',
  'approveExpenses',
  'viewNegotiations',
  'manageNegotiations',
  'paymentTermsEdit',
  'manageSites',
  'manageBilling',
  'manageReservations',
  'operateKiosk',
  'exportData',
  'designDocuments',
  'viewPersonalData',
  'manageIntegrations',
  'manageConfiguration',
  'deployToProd',
  'deployToDev',
  'accessProd',
  'viewAnalytics',
  'useMessages',
  'makeReservations',
  'viewCalendar',
  'viewDirectory',
  'viewMyMoney',
  'viewDocuments',
  'managePurchases',
  'recordOutgoingPayments',
  'manageLease',
  'managePrivacy',
  'viewStock',
  'manageStock',
  'approveStockAdjustments',
  'manageBillingCustomers',
  'countStock',
  'configureTill',
  'overrideTillPrice',
  'approveCounterDiscounts',
  'viewRoster',
  'checkInSessions',
  'readClientRecords',
  'writeClientRecords',
  'recordClientConsent',
  'administerClientRecords',
  'bookOwnAppointments',
  'reserveRooms',
  'auditClientRecords',
  'viewPay',
  'managePay',
  'recordProjectTime',
};

/// The surfaces, for the app's list of all.
const List<RecorderSurface> workspaceSurfaces = [
  RecorderSurface(WorkspaceSurfaces.features, page: '/features'),
  RecorderSurface(WorkspaceSurfaces.roles, page: '/roles'),
];

/// What each action may say of itself and how it can end.
const List<ActionSpec> workspaceActionSpecs = [
  ActionSpec(
    WorkspaceActions.switchFeature,
    surface: WorkspaceSurfaces.features,
    kind: ActionKind.submit,
    targets: workspaceFeatureKeys,
    payloadFields: {'switch_to'},
    outcomes: {
      SettingOutcomes.saved,
      SettingOutcomes.notSaved,
      SettingOutcomes.unknown,
    },
    replacesPress: true,
  ),
  ActionSpec(
    WorkspaceActions.declineOptIn,
    surface: WorkspaceSurfaces.features,
    kind: ActionKind.cancel,
  ),
  ActionSpec(
    WorkspaceActions.togglePermission,
    surface: WorkspaceSurfaces.roles,
    kind: ActionKind.submit,
    targets: workspacePermissionKeys,
    payloadFields: {'role_kind', 'switch_to'},
    outcomes: SettingOutcomes.all,
    replacesPress: true,
  ),
  ActionSpec(
    WorkspaceActions.saveRole,
    surface: WorkspaceSurfaces.roles,
    kind: ActionKind.submit,
    payloadFields: {'role_change'},
    outcomes: SettingOutcomes.all,
  ),
  ActionSpec(
    WorkspaceActions.giveRole,
    surface: WorkspaceSurfaces.roles,
    kind: ActionKind.submit,
    payloadFields: {'switch_to'},
    outcomes: SettingOutcomes.all,
    replacesPress: true,
  ),
  ActionSpec(
    WorkspaceActions.cancelRoleEdit,
    surface: WorkspaceSurfaces.roles,
    kind: ActionKind.cancel,
  ),
];
