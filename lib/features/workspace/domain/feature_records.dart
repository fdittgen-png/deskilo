// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

/// The functions that have records of their own: what people wrote with them stays stored while they are off. The
/// database names their tables (feature_record_sources); test/lint/feature_records_declared_test.dart holds the two lists
/// together. A switch of any other function asks nobody how much it leaves behind.
const Set<WorkspaceFeature> featuresWithRecords = {
  WorkspaceFeature.accountingPeriods,
  WorkspaceFeature.assetRegister,
  WorkspaceFeature.billingCustomers,
  WorkspaceFeature.carnets,
  WorkspaceFeature.counterOfflineCash,
  WorkspaceFeature.counterReceipts,
  WorkspaceFeature.counterTillSessions,
  WorkspaceFeature.customFields,
  WorkspaceFeature.customerItemCodes,
  WorkspaceFeature.customerQuotes,
  WorkspaceFeature.dataTakeOn,
  WorkspaceFeature.dunning,
  WorkspaceFeature.employees,
  WorkspaceFeature.expenseRepartition,
  WorkspaceFeature.externalRooms,
  WorkspaceFeature.goodsDelivery,
  WorkspaceFeature.guestParticipation,
  WorkspaceFeature.guestPasses,
  WorkspaceFeature.invoiceCreditNotes,
  WorkspaceFeature.invoicing,
  WorkspaceFeature.oneTimeCustomers,
  WorkspaceFeature.placeBooking,
  WorkspaceFeature.premisesLease,
  WorkspaceFeature.priceNegotiations,
  WorkspaceFeature.privacyRecords,
  WorkspaceFeature.projectMilestones,
  WorkspaceFeature.projectSchedule,
  WorkspaceFeature.projectTime,
  WorkspaceFeature.purchaseOrders,
  WorkspaceFeature.purchases,
  WorkspaceFeature.salesOrders,
  WorkspaceFeature.scheduledExpenses,
  WorkspaceFeature.serviceFulfilment,
  WorkspaceFeature.services,
  WorkspaceFeature.sessionAppointments,
  WorkspaceFeature.sessionFreelanceFees,
  WorkspaceFeature.sessionPasses,
  WorkspaceFeature.sessionRequests,
  WorkspaceFeature.sessionRoomHire,
  WorkspaceFeature.sessionRoomReservations,
  WorkspaceFeature.sessions,
  WorkspaceFeature.spaceRental,
  WorkspaceFeature.standaloneInvoicing,
  WorkspaceFeature.stockCounts,
  WorkspaceFeature.stockCycleCounts,
  WorkspaceFeature.stockHandlingUnits,
  WorkspaceFeature.stockLots,
  WorkspaceFeature.stockManagement,
  WorkspaceFeature.stockReceiving,
  WorkspaceFeature.stockRecipes,
  WorkspaceFeature.stockReturns,
  WorkspaceFeature.stockTags,
  WorkspaceFeature.stockTakeOut,
  WorkspaceFeature.supplierContacts,
  WorkspaceFeature.vatDeclarations,
};

/// The functions whose records are left out of the export of the business, each for a reason of its own (they are private,
/// the bank has them, or two businesses share them). Nobody counts them for a switch either, but they stay stored like all
/// others: the question names the function without a number.
const Set<WorkspaceFeature> featuresWithUncountedRecords = {
  WorkspaceFeature.documents,
  WorkspaceFeature.messagesHub,
  WorkspaceFeature.memberNotifications,
  WorkspaceFeature.spaceInquiries,
  WorkspaceFeature.placeFeedback,
  WorkspaceFeature.bankImport,
  WorkspaceFeature.clientRecords,
  WorkspaceFeature.memberAbsences,
  WorkspaceFeature.managedProfiles,
  WorkspaceFeature.managedProfileAccess,
  WorkspaceFeature.interWorkspaceOrders,
};

/// Reads how many records of a function a business has stored.
abstract interface class FeatureRecordsReader {
  /// The number of records of each of [features] in [workspaceId], those without any left out. Only whoever may switch
  /// functions is answered.
  Future<Map<WorkspaceFeature, int>> count(String workspaceId, Set<WorkspaceFeature> features);
}
