// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1528 — one name per permission, for every screen that shows them.
//
// The built-in role matrix (#513) and the editor for a workspace's own
// roles are looking at the same catalogue, so they say the same words.
// Two copies of this switch would drift the day somebody adds a
// permission and updates one of them.
import '../../../../core/l10n/right_names.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/workspace_permission.dart';

/// The name of [permission], for every screen that shows it.
String permissionLabel(AppLocalizations l10n, WorkspacePermission permission) =>
    rightName(l10n, permission.wireName) ?? permission.name;

/// #3628 — one line of what each permission allows, beside its name. Data,
/// not a branch per permission: `roles_desk_test` pins that every
/// permission has its line.
final Map<WorkspacePermission, String Function(AppLocalizations)> _allows = {
  WorkspacePermission.manageRoles: (l10n) => l10n.permAllowsManageRoles,
  WorkspacePermission.manageMembers: (l10n) => l10n.permAllowsManageMembers,
  WorkspacePermission.manageValidation: (l10n) => l10n.permAllowsManageValidation,
  WorkspacePermission.workspaceSettings: (l10n) => l10n.permAllowsWorkspaceSettings,
  WorkspacePermission.issueInvoices: (l10n) => l10n.permAllowsIssueInvoices,
  WorkspacePermission.viewFinances: (l10n) => l10n.permAllowsViewFinances,
  WorkspacePermission.manageDocuments: (l10n) => l10n.permAllowsManageDocuments,
  WorkspacePermission.manageServices: (l10n) => l10n.permAllowsManageServices,
  WorkspacePermission.approveExpenses: (l10n) => l10n.permAllowsApproveExpenses,
  WorkspacePermission.viewNegotiations: (l10n) => l10n.permAllowsViewNegotiations,
  WorkspacePermission.manageNegotiations: (l10n) => l10n.permAllowsManageNegotiations,
  WorkspacePermission.paymentTermsEdit: (l10n) => l10n.permAllowsPaymentTermsEdit,
  WorkspacePermission.manageSites: (l10n) => l10n.permAllowsManageSites,
  WorkspacePermission.manageBilling: (l10n) => l10n.permAllowsManageBilling,
  WorkspacePermission.manageReservations: (l10n) => l10n.permAllowsManageReservations,
  WorkspacePermission.operateKiosk: (l10n) => l10n.permAllowsOperateKiosk,
  WorkspacePermission.exportData: (l10n) => l10n.permAllowsExportData,
  WorkspacePermission.designDocuments: (l10n) => l10n.permAllowsDesignDocuments,
  WorkspacePermission.viewPersonalData: (l10n) => l10n.permAllowsViewPersonalData,
  WorkspacePermission.manageIntegrations: (l10n) => l10n.permAllowsManageIntegrations,
  WorkspacePermission.manageConfiguration: (l10n) => l10n.permAllowsManageConfiguration,
  WorkspacePermission.deployToProd: (l10n) => l10n.permAllowsDeployToProd,
  WorkspacePermission.deployToDev: (l10n) => l10n.permAllowsDeployToDev,
  WorkspacePermission.accessProd: (l10n) => l10n.permAllowsAccessProd,
  WorkspacePermission.viewAnalytics: (l10n) => l10n.permAllowsViewAnalytics,
  WorkspacePermission.useMessages: (l10n) => l10n.permAllowsUseMessages,
  WorkspacePermission.makeReservations: (l10n) => l10n.permAllowsMakeReservations,
  WorkspacePermission.viewCalendar: (l10n) => l10n.permAllowsViewCalendar,
  WorkspacePermission.viewDirectory: (l10n) => l10n.permAllowsViewDirectory,
  WorkspacePermission.viewMyMoney: (l10n) => l10n.permAllowsViewMyMoney,
  WorkspacePermission.viewDocuments: (l10n) => l10n.permAllowsViewDocuments,
  WorkspacePermission.managePurchases: (l10n) => l10n.permAllowsManagePurchases,
  WorkspacePermission.recordOutgoingPayments: (l10n) => l10n.permAllowsRecordOutgoingPayments,
  WorkspacePermission.manageLease: (l10n) => l10n.permAllowsManageLease,
  WorkspacePermission.managePrivacy: (l10n) => l10n.permAllowsManagePrivacy,
  WorkspacePermission.viewStock: (l10n) => l10n.permAllowsViewStock,
  WorkspacePermission.manageStock: (l10n) => l10n.permAllowsManageStock,
  WorkspacePermission.approveStockAdjustments: (l10n) => l10n.permAllowsApproveStockAdjustments,
  WorkspacePermission.manageBillingCustomers: (l10n) => l10n.permAllowsManageBillingCustomers,
  WorkspacePermission.countStock: (l10n) => l10n.permAllowsCountStock,
  WorkspacePermission.configureTill: (l10n) => l10n.permAllowsConfigureTill,
  WorkspacePermission.overrideTillPrice: (l10n) => l10n.permAllowsOverrideTillPrice,
  WorkspacePermission.approveCounterDiscounts: (l10n) => l10n.permAllowsApproveCounterDiscounts,
  WorkspacePermission.viewRoster: (l10n) => l10n.permAllowsViewRoster,
  WorkspacePermission.checkInSessions: (l10n) => l10n.permAllowsCheckInSessions,
  WorkspacePermission.readClientRecords: (l10n) => l10n.permAllowsReadClientRecords,
  WorkspacePermission.writeClientRecords: (l10n) => l10n.permAllowsWriteClientRecords,
  WorkspacePermission.recordClientConsent: (l10n) => l10n.permAllowsRecordClientConsent,
  WorkspacePermission.administerClientRecords: (l10n) => l10n.permAllowsAdministerClientRecords,
  WorkspacePermission.bookOwnAppointments: (l10n) => l10n.permAllowsBookOwnAppointments,
  WorkspacePermission.reserveRooms: (l10n) => l10n.permAllowsReserveRooms,
  WorkspacePermission.auditClientRecords: (l10n) => l10n.permAllowsAuditClientRecords,
  WorkspacePermission.viewPay: (l10n) => l10n.permAllowsViewPay,
  WorkspacePermission.managePay: (l10n) => l10n.permAllowsManagePay,
  WorkspacePermission.recordProjectTime: (l10n) => l10n.permAllowsRecordProjectTime,
};

/// The line of what [permission] allows.
String permissionAllows(AppLocalizations l10n, WorkspacePermission permission) =>
    _allows[permission]!(l10n);
