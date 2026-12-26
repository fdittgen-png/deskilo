// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1528 — one name per permission, for every screen that shows them.
//
// The built-in role matrix (#513) and the editor for a workspace's own
// roles are looking at the same catalogue, so they say the same words.
// Two copies of this switch would drift the day somebody adds a
// permission and updates one of them.
import '../../../../l10n/app_localizations.dart';
import '../../domain/workspace_permission.dart';

String permissionLabel(AppLocalizations l10n, WorkspacePermission permission) =>
    switch (permission) {
        WorkspacePermission.manageRoles =>
          l10n.permManageRoles,
        WorkspacePermission.manageMembers =>
          l10n.permManageMembers,
        WorkspacePermission.manageValidation =>
          l10n.permManageValidation,
        WorkspacePermission.workspaceSettings =>
          l10n.permWorkspaceSettings,
        WorkspacePermission.issueInvoices =>
          l10n.permIssueInvoices,
        WorkspacePermission.viewFinances =>
          l10n.permViewFinances,
        WorkspacePermission.manageDocuments =>
          l10n.permManageDocuments,
        WorkspacePermission.manageServices =>
          l10n.permManageServices,
        WorkspacePermission.approveExpenses =>
          l10n.permApproveExpenses,
        WorkspacePermission.viewNegotiations =>
          l10n.permViewNegotiations,
        WorkspacePermission.manageNegotiations =>
          l10n.permManageNegotiations,
        WorkspacePermission.paymentTermsEdit =>
          l10n.permPaymentTermsEdit,
        WorkspacePermission.manageSites =>
          l10n.permManageSites,
        WorkspacePermission.manageBilling =>
          l10n.permManageBilling,
        WorkspacePermission.manageReservations =>
          l10n.permManageReservations,
        WorkspacePermission.operateKiosk =>
          l10n.permOperateKiosk,
        WorkspacePermission.exportData =>
          l10n.permExportData,
        WorkspacePermission.designDocuments =>
          l10n.permDesignDocuments,
        WorkspacePermission.viewPersonalData =>
          l10n.permViewPersonalData,
        WorkspacePermission.manageIntegrations =>
          l10n.permManageIntegrations,
        WorkspacePermission.manageConfiguration =>
          l10n.permManageConfiguration,
        WorkspacePermission.deployToProd =>
          l10n.permDeployToProd,
        WorkspacePermission.deployToDev =>
          l10n.permDeployToDev,
        WorkspacePermission.accessProd =>
          l10n.permAccessProd,
        WorkspacePermission.viewAnalytics =>
          l10n.permViewAnalytics,
        _ => _laterLabel(l10n, permission),
      };

/// The permissions added after the administration ones; kept apart so the
/// main switch does not grow with the catalogue.
String _laterLabel(AppLocalizations l10n, WorkspacePermission permission) =>
    switch (permission) {
        WorkspacePermission.useMessages =>
          l10n.permUseMessages,
        WorkspacePermission.makeReservations =>
          l10n.permMakeReservations,
        WorkspacePermission.viewCalendar =>
          l10n.permViewCalendar,
        WorkspacePermission.viewDirectory =>
          l10n.permViewDirectory,
        WorkspacePermission.viewMyMoney =>
          l10n.permViewMyMoney,
        WorkspacePermission.viewDocuments =>
          l10n.permViewDocuments,
        WorkspacePermission.managePurchases =>
          l10n.permManagePurchases,
        WorkspacePermission.recordOutgoingPayments =>
          l10n.permRecordOutgoingPayments,
        WorkspacePermission.manageLease =>
          l10n.permManageLease,
        WorkspacePermission.managePrivacy =>
          l10n.permManagePrivacy,
        WorkspacePermission.viewStock =>
          l10n.permViewStock,
        WorkspacePermission.manageStock =>
          l10n.permManageStock,
        WorkspacePermission.approveStockAdjustments =>
          l10n.permApproveStockAdjustments,
        WorkspacePermission.manageBillingCustomers =>
          l10n.permManageBillingCustomers,
        WorkspacePermission.countStock =>
          l10n.permCountStock,
        WorkspacePermission.configureTill =>
          l10n.permConfigureTill,
        WorkspacePermission.overrideTillPrice =>
          l10n.permOverrideTillPrice,
        WorkspacePermission.approveCounterDiscounts =>
          l10n.permApproveCounterDiscounts,
        WorkspacePermission.viewRoster => l10n.permViewRoster,
        WorkspacePermission.checkInSessions => l10n.permCheckInSessions,
        WorkspacePermission.bookOwnAppointments => l10n.permBookOwnAppointments,
        WorkspacePermission.reserveRooms => l10n.permReserveRooms,
        _ => _clientRecordLabel(l10n, permission),
      };

/// The rights on what is kept of one person: their client record, and their pay.
String _clientRecordLabel(AppLocalizations l10n, WorkspacePermission permission) => switch (permission) {
      WorkspacePermission.readClientRecords => l10n.permReadClientRecords,
      WorkspacePermission.writeClientRecords => l10n.permWriteClientRecords,
      WorkspacePermission.recordClientConsent => l10n.permRecordClientConsent,
      WorkspacePermission.administerClientRecords => l10n.permAdministerClientRecords,
      WorkspacePermission.auditClientRecords => l10n.permAuditClientRecords,
      WorkspacePermission.viewPay => l10n.permViewPay,
      WorkspacePermission.managePay => l10n.permManagePay,
      WorkspacePermission.recordProjectTime => l10n.permRecordProjectTime,
      _ => permission.name,
    };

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
