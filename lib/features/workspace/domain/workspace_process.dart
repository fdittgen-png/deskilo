// SPDX-License-Identifier: AGPL-3.0-or-later
import 'workspace_feature.dart';

/// Business membership only. Dependencies/defaults remain in featureManifest.
/// A server-side effect is still selectable when it represents a user outcome.
/// Only unsupported capabilities are internal, with an explicit reason; shared
/// prerequisites retain one business home and are referenced through requires.
class WorkspaceProcess {
  const WorkspaceProcess(this.key, this.subprocesses);
  final String key;
  final List<WorkspaceSubprocess> subprocesses;
  String get titleKey => 'process${key[0].toUpperCase()}${key.substring(1)}';
  String get descriptionKey => '${titleKey}Desc';
}

class WorkspaceSubprocess {
  const WorkspaceSubprocess(this.key, this.capabilities);
  final String key;
  final List<WorkspaceFeature> capabilities;
  String get titleKey => 'subprocess${key[0].toUpperCase()}${key.substring(1)}';
  String get descriptionKey => '${titleKey}Desc';
}

const internalCapabilities = <WorkspaceFeature, String>{
  WorkspaceFeature.personalShell:
      'Read from the installation registry defaults, never from a workspace '
      '(#2552): a per-workspace switch has no effect until the personal home '
      'publishes its own platform values (#2561, #2563).',
  WorkspaceFeature.availabilitySearch:
      'The installation decides it, never a business (#2833, ADR 0055 '
      'decision 7): the person searches the businesses other installations '
      'publish, so no process of one business owns it.',
};

/// The capabilities a business decides about but cannot switch on yet, each
/// with why. Unlike an internal capability, one a business stores on stays
/// among the switches until it is switched off: the server acts on it, so its
/// owner must see it and be able to end it.
const notOfferedYet = <WorkspaceFeature, String>{
  WorkspaceFeature.guestParticipation:
      'No page of the app asks for a visit or admits one yet, so switching it '
      'on would let the server take visits nobody can see.',
};

/// What no page names for a business that stores [raw] on: the internal
/// capabilities always, and one that is not offered yet unless it is on.
Map<WorkspaceFeature, String> hiddenCapabilities(Set<WorkspaceFeature> raw) => {
  ...internalCapabilities,
  for (final MapEntry(key: feature, value: why) in notOfferedYet.entries)
    if (!raw.contains(feature)) feature: why,
};

/// #4875 -- what a business in [country] neither counts nor switches on: the
/// [hiddenCapabilities], and a feature another country's law asks for that
/// [raw] does not hold (one stored on stays, so it can still be switched off).
/// The switches, the process cards and their switch-on preview all read it, so
/// both views count the same features. [asked] is the function somebody was
/// sent to the switches for: it is listed even when the country does not offer
/// it, since its row says why it cannot be switched on.
Map<WorkspaceFeature, String> notSelectableIn(
  String? country,
  Set<WorkspaceFeature> raw, {
  WorkspaceFeature? asked,
}) => {
  ...hiddenCapabilities(raw),
  for (final entry in featureManifest.values)
    if (entry.feature != asked &&
        !raw.contains(entry.feature) &&
        !featureAvailableIn(entry.availableIn, country))
      entry.feature: 'Not offered in $country (#2454).',
};

const workspaceProcesses = <WorkspaceProcess>[
  WorkspaceProcess('workspaceAccess', [
    WorkspaceSubprocess('people', [
      WorkspaceFeature.membersDirectory,
      WorkspaceFeature.coOwner,
      WorkspaceFeature.roleManagement,
      WorkspaceFeature.roleAssignment,
      WorkspaceFeature.customRoles,
      WorkspaceFeature.customFields,
      WorkspaceFeature.personalInfo,
      WorkspaceFeature.managedProfiles,
      WorkspaceFeature.managedProfileAccess,
      WorkspaceFeature.memberPage,
      WorkspaceFeature.memberOrigin,
      WorkspaceFeature.memberEnvironments,
      // #1835 — people who take part without being members: a visit is
      // admitted here, beside the people it is not a membership of.
      WorkspaceFeature.guestParticipation,
      // #3308 — a pass sold to a guest at the desk, beside the visits.
      WorkspaceFeature.guestPasses,
      WorkspaceFeature.memberAbsences,
      WorkspaceFeature.employees,
    ]),
    WorkspaceSubprocess('physicalAccess', [
      WorkspaceFeature.kioskMode,
      WorkspaceFeature.nfcBadges,
      WorkspaceFeature.nfcSeatTags,
      WorkspaceFeature.qrBadges,
      WorkspaceFeature.kioskMemberPhotos,
      WorkspaceFeature.badgeSignIn,
      WorkspaceFeature.kioskEnrolment,
      WorkspaceFeature.spaceQrCodes,
    ]),
  ]),
  WorkspaceProcess('spaceManagement', [
    WorkspaceSubprocess('structure', [
      // #3550 — the places themselves: the parent of every place flag.
      WorkspaceFeature.placeBooking,
      WorkspaceFeature.spaceRental, // #4690
      WorkspaceFeature.multiSite,
      WorkspaceFeature.planObjectDelete,
      WorkspaceFeature.planDecor,
      WorkspaceFeature.adminSeatBlocking,
    ]),
    WorkspaceSubprocess('availability', [
      WorkspaceFeature.workingHours,
      WorkspaceFeature.publicHolidays,
      WorkspaceFeature.holidayImport,
      WorkspaceFeature.capacityKpi,
    ]),
    WorkspaceSubprocess('presentation', [
      WorkspaceFeature.planMemberPhotos,
      WorkspaceFeature.uniqueMonograms,
      WorkspaceFeature.singleRoomLevelNames,
      WorkspaceFeature.workspaceVocabulary,
      WorkspaceFeature.workspaceBranding,
      WorkspaceFeature.publicListings,
    ]),
  ]),
  WorkspaceProcess('reservationsUsage', [
    WorkspaceSubprocess('reservations', [
      WorkspaceFeature.seriesBooking,
      WorkspaceFeature.bookForOthers,
      WorkspaceFeature.levelBooking,
      WorkspaceFeature.meetingRooms,
      WorkspaceFeature.parking,
      WorkspaceFeature.externalRooms,
      WorkspaceFeature.adminLevelAssign,
      WorkspaceFeature.bookingPolicies,
      WorkspaceFeature.bookingGate,
      WorkspaceFeature.seatDayTimeline,
      // #1643 — what a member does WITH a booking they hold: take it
      // into their own calendar. A reservation capability, not a
      // calendar one — the Calendar tab aggregates; this exports.
      WorkspaceFeature.calendarFileExport,
    ]),
    WorkspaceSubprocess('attendance', [
      WorkspaceFeature.autoCheckInOut,
      WorkspaceFeature.usageRecords,
    ]),
  ]),
  WorkspaceProcess('coordination', [
    WorkspaceSubprocess('calendar', [
      WorkspaceFeature.calendarTab,
      WorkspaceFeature.calendarHub,
      WorkspaceFeature.calendarViews,
      WorkspaceFeature.calendarValidations,
    ]),
    WorkspaceSubprocess('decisions', [
      WorkspaceFeature.eventsTab,
      WorkspaceFeature.validationScopes,
      WorkspaceFeature.validationChain,
      WorkspaceFeature.deletionRequests,
    ]),
    WorkspaceSubprocess('communication', [
      WorkspaceFeature.memberNotifications,
      WorkspaceFeature.notificationGrouping,
      WorkspaceFeature.richMessageRefs,
      WorkspaceFeature.messageGestures,
      WorkspaceFeature.messagesHub,
      WorkspaceFeature.spaceInquiries,
      WorkspaceFeature.messageForwarding,
      WorkspaceFeature.captureProtection,
      WorkspaceFeature.messageMentions,
    ]),
  ]),
  WorkspaceProcess('membershipCommerce', [
    WorkspaceSubprocess('pricing', [
      WorkspaceFeature.services,
      WorkspaceFeature.serviceCategories, // #4529
      WorkspaceFeature.promotions, // #4681
      WorkspaceFeature.sessions, // #3630
      WorkspaceFeature.sessionPasses, // #3633
      WorkspaceFeature.sessionNotices, // #3639
      WorkspaceFeature.sessionAppointments, // #3637
      WorkspaceFeature.sessionRequests, // a class joined on request, accepted or declined by the business
      WorkspaceFeature.sessionRoomReservations, // a practitioner reserves a room
      WorkspaceFeature.sessionRoomHire, // and pays for it
      WorkspaceFeature.accessorySupplements,
      WorkspaceFeature.priceNegotiations,
      WorkspaceFeature.memberPaymentTerms,
      WorkspaceFeature.paymentTermProfiles, // #4522
      WorkspaceFeature.carnets,
      WorkspaceFeature.useCatalogue, // #4718
      // #4184
      WorkspaceFeature.counterReceipts,
      // #4367
      WorkspaceFeature.counterTillSessions,
      // #4373
      WorkspaceFeature.counterOfflineCash,
      // #4448
      WorkspaceFeature.counterTillLayout,
      // #4368
      WorkspaceFeature.counterReceiptPrinter,
      // #4466
      WorkspaceFeature.counterEmbeddedTerminal,
      // #4514
      WorkspaceFeature.counterCashReasons,
      // #4520
      WorkspaceFeature.counterStockOnKeys,
      // #4530
      WorkspaceFeature.tillCategories,
      // #4372
      WorkspaceFeature.counterTagSales,
      // #4369, #4371
      WorkspaceFeature.counterTseDe, WorkspaceFeature.counterIscaFr,
    ]),
  ]),
  // #4449 — the goods the business keeps, moves, counts and traces: out of pricing, into a process of their own.
  WorkspaceProcess('goodsStock', [
    WorkspaceSubprocess('stockItems', [
      // #3824 — the goods ledger, beside the catalogue whose rows it keeps.
      WorkspaceFeature.stockManagement,
      // #4361
      WorkspaceFeature.stockItemGroups,
      // #4523
      WorkspaceFeature.stockLabels,
      // #4442
      WorkspaceFeature.unitsOfMeasure,
      // #4435
      WorkspaceFeature.stockHandlingUnits,
    ]),
    WorkspaceSubprocess('stockMovements', [
      // #4171 — a delivery put away into stock.
      WorkspaceFeature.stockReceiving,
      // #4170 — goods taken out for use or as a loss.
      WorkspaceFeature.stockTakeOut,
      // what a dish or a kit is made of
      WorkspaceFeature.stockRecipes,
      // #4172 — bounded returns and corrections of stock movements.
      WorkspaceFeature.stockReturns,
    ]),
    WorkspaceSubprocess('stockControl', [
      // #4172 — counts of stock, approved before they move it.
      WorkspaceFeature.stockCounts,
      // #4295 — scheduled cycle counts.
      WorkspaceFeature.stockCycleCounts,
      // #4537 — a count's difference with a coded reason.
      WorkspaceFeature.stockCountReasons,
      // #4294 — reorder points, low-stock alerts and the replenishment list.
      WorkspaceFeature.stockReorder,
    ]),
    WorkspaceSubprocess('stockTracking', [
      // #4169 — lots and expiry on those goods.
      WorkspaceFeature.stockLots,
      // #4431
      WorkspaceFeature.stockExpiryReport,
      // #4359 — scanning.
      WorkspaceFeature.stockScanning,
      // #4362 — RFID tags.
      WorkspaceFeature.stockTags,
      // #4364
      WorkspaceFeature.stockTagReads,
    ]),
  ]),
  WorkspaceProcess('billingPayments', [
    WorkspaceSubprocess('records', [
      WorkspaceFeature.moneyTab,
      WorkspaceFeature.financeFaces,
      WorkspaceFeature.memberReports,
    ]),
    WorkspaceSubprocess('invoicing', [
      WorkspaceFeature.invoicing,
      WorkspaceFeature.adminInvoicing,
      WorkspaceFeature.subscriptionInvoices,
      WorkspaceFeature.usageInvoices,
      WorkspaceFeature.invoiceSettlement,
      WorkspaceFeature.invoiceJourney,
      WorkspaceFeature.invoicingWizard,
      WorkspaceFeature.settlementFold,
      WorkspaceFeature.numberSequences,
      WorkspaceFeature.standaloneInvoicing,
      WorkspaceFeature.invoiceCreditNotes, // #4558
      WorkspaceFeature.goodsDelivery, // #4561
      // #4164 — beside the invoices: whom they are made out to.
      WorkspaceFeature.billingCustomers,
            // #4166 — before the invoices: the offer that becomes the first one.
            WorkspaceFeature.customerQuotes,
            // #4623 — between the offer and the invoice: what the customer ordered.
            WorkspaceFeature.salesOrders,
            // an order for a customer met once, who is made by the order and kept out of the list
            WorkspaceFeature.oneTimeCustomers,
            // #4178 — after the offer and the invoice: the work that is delivered.
            WorkspaceFeature.serviceFulfilment,
      WorkspaceFeature.projectSchedule,
      WorkspaceFeature.projectTime,
      WorkspaceFeature.projectMilestones,
      WorkspaceFeature.deliveryCharges,
      WorkspaceFeature.customerItemCodes,
      WorkspaceFeature.interWorkspaceOrders,
      WorkspaceFeature.businessesOnOtherServers,
    ]),
    WorkspaceSubprocess('collection', [
      WorkspaceFeature.onlinePayments,
      WorkspaceFeature.dunning,
      WorkspaceFeature.paymentReminders,
      WorkspaceFeature.reminderEmail,
      WorkspaceFeature.invoiceEmail,
    ]),
    WorkspaceSubprocess('expenses', [
      WorkspaceFeature.supplyExpenses,
      WorkspaceFeature.expenseCategories, // #4512
      WorkspaceFeature.supplierContacts, // #4518
      WorkspaceFeature.expenseRepartitionWizard,
      WorkspaceFeature.scheduledExpenses,
      WorkspaceFeature.expenseRepartition,
      WorkspaceFeature.purchases,
      WorkspaceFeature.premisesLease,
      WorkspaceFeature.assetRegister,
      WorkspaceFeature.purchaseAnalytics,
      WorkspaceFeature.foreignCurrencyPurchases,
      WorkspaceFeature.purchaseOrders,
      WorkspaceFeature.sessionFreelanceFees,
    ]),
    WorkspaceSubprocess('tax', [
      WorkspaceFeature.accountingBook,
      WorkspaceFeature.accountingPeriods,
      WorkspaceFeature.accountingConnectors,
      WorkspaceFeature.accountingExportProfiles, // #4532
      WorkspaceFeature.bankImport,
      WorkspaceFeature.vatManagement,
      WorkspaceFeature.vatDeclarations,
      WorkspaceFeature.vatFilingProfiles, // #4533
      WorkspaceFeature.mtdSubmission,
      WorkspaceFeature.vatGroups,
      WorkspaceFeature.vatRateHistory,
      WorkspaceFeature.vatCounterparty,
      WorkspaceFeature.supplyClassification,
      WorkspaceFeature.viesVerification,
      WorkspaceFeature.recapitulativeStatement,
      WorkspaceFeature.inputVat,
      WorkspaceFeature.salesTax,
    ]),
  ]),
  WorkspaceProcess('documentsInformation', [
    WorkspaceSubprocess('documents', [
      WorkspaceFeature.documents,
      WorkspaceFeature.pdfExport,
      WorkspaceFeature.invoicePdfTemplate,
      WorkspaceFeature.invoiceAddressWindow,
      WorkspaceFeature.letterStandard,
    ]),
    WorkspaceSubprocess('reportDesign', [
      WorkspaceFeature.reportDesignExchange,
      WorkspaceFeature.reportLayouts,
      WorkspaceFeature.reportTexts,
      WorkspaceFeature.reportDesigner,
      WorkspaceFeature.biReportDesigner,
      WorkspaceFeature.usageReport,
      WorkspaceFeature.vatReport,
    ]),
    WorkspaceSubprocess('privacy', [
      WorkspaceFeature.dataAccessLog,
      WorkspaceFeature.memberDataExport,
      WorkspaceFeature.privacyRecords, // #4534
      WorkspaceFeature.clientRecords, // #4182 what a business keeps about a customer, and who read it
      WorkspaceFeature.dataExport,
      // #2862 — the same data as a readable report, beside the workbook.
      WorkspaceFeature.dataReport,
      // #1514 — filming mode belongs with the privacy obligations and
      // not with the look-and-feel switches: what it decides is whether
      // a picture of this space may carry a member's personal data.
      WorkspaceFeature.recordingPrivacy,
      WorkspaceFeature.dataTakeOn,
    ]),
  ]),
  WorkspaceProcess('operations', [
    WorkspaceSubprocess('configuration', [
      WorkspaceFeature.workspaceStatus,
      WorkspaceFeature.environmentPairs,
      // #4004 — beside the twins: the businesses a customer runs, each
      // country or currency a house of its own in the organisation.
      WorkspaceFeature.organisation,
      // #4621 — the summary of every business a person runs, the page they open on.
      WorkspaceFeature.businessesSummary,
      WorkspaceFeature.deployments,
      WorkspaceFeature.configurationTransfer,
      // #2484 — beside the other ways an administrator shapes the workspace.
      WorkspaceFeature.configurableSettings,
      WorkspaceFeature.workspaceLibrary,
      WorkspaceFeature.instanceWizard,
      // #2869 — the setup guide: how an owner configures the whole space.
      WorkspaceFeature.setupGuide,
      // #4731 — where each form's time goes, for the installation's operator.
      WorkspaceFeature.performanceTraces,
      WorkspaceFeature.systemDate,
    ]),
    WorkspaceSubprocess('experience', [
      // #1247 — what needs a person, ranked. Under operations because
      // it is how an administrator starts their day, not a setting.
      WorkspaceFeature.decisionSurface,
      // #2583 — the overview: the same question plus the figures.
      WorkspaceFeature.workspaceOverview,
      WorkspaceFeature.formHelpHints,
      // #1654 — beside the help hints, for the same reason: optional
      // guidance on an existing screen, not a right anybody holds.
      WorkspaceFeature.memberGettingStarted,
      // #2185 — a member's own marks on the places they book, not a right
      // anybody holds.
      WorkspaceFeature.placeFeedback,
      // #1865 — beside the guidance for the same reason: a person's own
      // record of how a task is done, not a right anybody holds.
      WorkspaceFeature.taskRecorder,
      WorkspaceFeature.uiAnimations,
      // #3610 — how the app is found and driven, not a right anybody holds.
      WorkspaceFeature.quickSearch,
      WorkspaceFeature.regionalFormats,
      WorkspaceFeature.navigationStyle,
      // #1598 — beside navigationStyle, for the same reason: it decides
      // what the navigation offers a member, not what anyone may do.
      WorkspaceFeature.memberAccountMenu,
      // #4620 — beside them: which main activity opens the menu, not a right.
      WorkspaceFeature.mainActivitiesOrder,
      WorkspaceFeature.demoMode,
    ]),
  ]),
  WorkspaceProcess('integrations', [
    WorkspaceSubprocess('delivery', [
      WorkspaceFeature.pushNotifications,
      WorkspaceFeature.whatsappIntegration,
      WorkspaceFeature.einvoiceCustomerDelivery,
      // #1607 — an integration like the two above it: a channel a
      // workspace opens to the outside, not a right anybody holds.
      WorkspaceFeature.mcpAccess,
      WorkspaceFeature.webMcp,
    ]),
  ]),
];

/// Useful paths, rather than count-only failures, make additions actionable.
List<String> validateProcessRegistry(
  List<WorkspaceProcess> processes, {
  Map<WorkspaceFeature, String> internal = internalCapabilities,
}) {
  final errors = <String>[];
  final keys = <String>{};
  final homes = <WorkspaceFeature, String>{};
  for (final process in processes) {
    if (!keys.add(process.key)) errors.add('${process.key}: duplicate key');
    if (process.subprocesses.isEmpty) errors.add('${process.key}: empty process');
    for (final subprocess in process.subprocesses) {
      final path = '${process.key}/${subprocess.key}';
      if (!keys.add(subprocess.key)) errors.add('$path: duplicate key');
      if (subprocess.capabilities.isEmpty) errors.add('$path: empty subprocess');
      for (final feature in subprocess.capabilities) {
        if (homes.containsKey(feature) || internal.containsKey(feature)) {
          errors.add('$path/${feature.name}: duplicate membership');
        }
        homes[feature] = path;
      }
    }
  }
  for (final entry in internal.entries) {
    if (entry.value.trim().isEmpty) {
      errors.add('${entry.key.name}: internal reason missing');
    }
  }
  for (final feature in WorkspaceFeature.values) {
    if (!homes.containsKey(feature) && !internal.containsKey(feature)) {
      errors.add('${feature.name}: add it to workspaceProcesses in '
          'workspace_process.dart or classify it internal');
    }
    for (final parent in requirementChain(feature)) {
      if (!homes.containsKey(parent) && !internal.containsKey(parent)) {
        errors.add('${homes[feature]}/${feature.name}: unmapped prerequisite '
            '${parent.name}');
      }
    }
  }
  return errors;
}

/// The process whose subprocess names [feature], or null for a capability
/// no subprocess lists (an internal one reached through `requires`).
String? homeProcessOf(
  WorkspaceFeature feature, {
  List<WorkspaceProcess> processes = workspaceProcesses,
}) {
  for (final process in processes) {
    for (final subprocess in process.subprocesses) {
      if (subprocess.capabilities.contains(feature)) return process.key;
    }
  }
  return null;
}
