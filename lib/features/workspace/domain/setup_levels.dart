// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) — completeness as a level per process. Each process
// has ordered levels; a level lists the features it adds to the ones below
// it. Choosing level k of a process turns on its features up to k and off
// above it, so lowering a level is the same table read the other way. The
// presets are level vectors; the recommendation reads plain answers about
// the space and says why. Declarative and pure Dart: the app, the MCP and
// `web/setup.html` read the same table.

import 'package:meta/meta.dart';

import 'workspace_feature.dart';

// The plain questions and the rules that turn them into levels.
export 'setup_recommendation.dart';

/// The owner-facing processes, in the guide's order.
enum SetupProcess {
  bookings,
  community,
  money,
  payments,
  tax,
  purchases,
  presentation,
  operations,
  assistant,
}

/// One level of a process.
class SetupLevel {
  const SetupLevel(this.id, {required this.features, this.needs = const {}});

  /// Stable id within its process (`statements`, `invoices`, …).
  final String id;

  /// What this level adds to the levels below it.
  final Set<WorkspaceFeature> features;

  /// Levels of other processes this one cannot do without, by their
  /// minimum: the tax levels need invoices.
  final Map<SetupProcess, String> needs;
}

/// Every process's levels, lowest first. The first level of a process
/// that can be switched off entirely adds nothing.
const Map<SetupProcess, List<SetupLevel>> setupLevels = {
  SetupProcess.bookings: [
    // #3550 — a business without places (a studio, a practice, a salon)
    // books none: its kind's profile chooses this level.
    SetupLevel('none', features: {}),
    SetupLevel(
      'simple',
      features: {
        // #3550 — a business with places books them from the first level, with the place
        // features a new space has on that sat in other processes' levels (a level is
        // reached only when all its features are on).
        WorkspaceFeature.placeBooking,
        WorkspaceFeature.singleRoomLevelNames,
        WorkspaceFeature.placeFeedback,
        WorkspaceFeature.workingHours,
        WorkspaceFeature.bookingPolicies,
        WorkspaceFeature.bookingGate,
        WorkspaceFeature.seriesBooking,
        WorkspaceFeature.bookForOthers,
        WorkspaceFeature.seatDayTimeline,
        WorkspaceFeature.calendarFileExport,
        WorkspaceFeature.spaceQrCodes,
        WorkspaceFeature.planObjectDelete,
        WorkspaceFeature.planDecor,
      },
    ),
    SetupLevel(
      'resources',
      features: {
        // #3550 — place features a new space starts without.
        WorkspaceFeature.guestParticipation,
        WorkspaceFeature.planMemberPhotos,
        WorkspaceFeature.levelBooking,
        WorkspaceFeature.meetingRooms,
        WorkspaceFeature.parking,
        WorkspaceFeature.externalRooms, WorkspaceFeature.spaceRental, // #4690 a place rented out to a customer
        WorkspaceFeature.adminLevelAssign,
        WorkspaceFeature.adminSeatBlocking,
        WorkspaceFeature.multiSite,
        WorkspaceFeature.publicHolidays,
        WorkspaceFeature.holidayImport,
      },
    ),
    SetupLevel(
      'measured',
      features: {
        WorkspaceFeature.autoCheckInOut,
        WorkspaceFeature.capacityKpi,
        WorkspaceFeature.kioskMode,
        WorkspaceFeature.nfcBadges,
        WorkspaceFeature.nfcSeatTags,
        WorkspaceFeature.qrBadges,
        WorkspaceFeature.kioskMemberPhotos,
        WorkspaceFeature.badgeSignIn,
        WorkspaceFeature.kioskEnrolment,
      },
    ),
  ],
  SetupProcess.community: [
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
      },
    ),
  ],
  SetupProcess.money: [
    SetupLevel('none', features: {}),
    // Essentiel (ADR 0047): what members owe, without invoices or VAT.
    SetupLevel(
      'statements',
      features: {
        WorkspaceFeature.moneyTab,
        WorkspaceFeature.dataAccessLog,
        WorkspaceFeature.financeFaces,
        WorkspaceFeature.memberReports,
        WorkspaceFeature.services, WorkspaceFeature.serviceCategories, WorkspaceFeature.promotions, // #4529, #4681
        WorkspaceFeature.accessorySupplements,
        WorkspaceFeature.priceNegotiations,
      },
    ),
    SetupLevel(
      'invoices',
      features: {
        // #3308 — selling passes at the desk needs the invoices it issues.
        WorkspaceFeature.guestPasses,
        WorkspaceFeature.invoicing,
        WorkspaceFeature.workspaceStatus,
        WorkspaceFeature.usageReport,
        WorkspaceFeature.reportDesignExchange,
        WorkspaceFeature.reportTexts,
        WorkspaceFeature.reportLayouts,
        WorkspaceFeature.reportDesigner,
        WorkspaceFeature.letterStandard,
        WorkspaceFeature.paymentReminders,
        // #3673 — reminders by e-mail, beside the reminders they send.
        WorkspaceFeature.reminderEmail,
        // #3673 — invoices by e-mail, with the same sender.
        WorkspaceFeature.invoiceEmail,
        WorkspaceFeature.carnets, WorkspaceFeature.useCatalogue, // #4718 the passes and memberships on one page
        WorkspaceFeature.adminInvoicing,
        WorkspaceFeature.subscriptionInvoices,
        WorkspaceFeature.usageInvoices,
        // #4165 — a customer invoice without a member-month.
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.invoiceCreditNotes, // #4558
        WorkspaceFeature.usageRecords,
        WorkspaceFeature.invoiceSettlement,
        WorkspaceFeature.invoiceJourney,
        WorkspaceFeature.invoicingWizard,
        WorkspaceFeature.settlementFold,
        WorkspaceFeature.numberSequences,
        WorkspaceFeature.dunning,
        WorkspaceFeature.memberPaymentTerms, WorkspaceFeature.paymentTermProfiles,
        WorkspaceFeature.invoicePdfTemplate,
        WorkspaceFeature.invoiceAddressWindow,
        // #4164 — the people and businesses invoiced without an account.
        WorkspaceFeature.billingCustomers,
        // #4166, #4623 — the offers made to them before an invoice, and what they then order.
        WorkspaceFeature.customerQuotes, WorkspaceFeature.salesOrders,
        // #4178 — and the engagement a service becomes once it is ordered.
        WorkspaceFeature.serviceFulfilment, WorkspaceFeature.sessions, WorkspaceFeature.sessionPasses, // #3630, #3633 the sessions a studio gives its services as
      },
    ),
  ],
  SetupProcess.payments: [
    SetupLevel('off', features: {}),
    SetupLevel(
      'online',
      features: {WorkspaceFeature.onlinePayments},
      needs: {SetupProcess.money: 'statements'},
    ),
  ],
  SetupProcess.tax: [
    SetupLevel('none', features: {}),
    SetupLevel(
      'vat',
      needs: {SetupProcess.money: 'invoices'},
      features: {
        WorkspaceFeature.vatManagement,
        WorkspaceFeature.vatRateHistory,
        WorkspaceFeature.vatGroups,
        WorkspaceFeature.vatCounterparty,
        WorkspaceFeature.supplyClassification,
        WorkspaceFeature.vatDeclarations, WorkspaceFeature.vatFilingProfiles, // #4533
        WorkspaceFeature.inputVat,
        WorkspaceFeature.viesVerification,
        WorkspaceFeature.recapitulativeStatement,
        WorkspaceFeature.salesTax,
        WorkspaceFeature.vatReport,
      },
    ),
    SetupLevel(
      'books',
      needs: {SetupProcess.money: 'invoices'},
      features: {
        WorkspaceFeature.accountingBook,
        WorkspaceFeature.accountingPeriods,
        WorkspaceFeature.accountingConnectors, WorkspaceFeature.accountingExportProfiles, // #4532
        WorkspaceFeature.bankImport,
        WorkspaceFeature.einvoiceCustomerDelivery,
        WorkspaceFeature.mtdSubmission,
      },
    ),
  ],
  SetupProcess.purchases: [
    SetupLevel('none', features: {}),
    SetupLevel(
      'expenses',
      needs: {SetupProcess.money: 'invoices'},
      features: {
        WorkspaceFeature.supplyExpenses,
        WorkspaceFeature.expenseRepartition,
        WorkspaceFeature.expenseRepartitionWizard,
        WorkspaceFeature.scheduledExpenses,
        WorkspaceFeature.supplierContacts, WorkspaceFeature.expenseCategories,
      },
    ),
    SetupLevel(
      'full',
      needs: {SetupProcess.money: 'invoices'},
      features: {
        WorkspaceFeature.purchases,
        WorkspaceFeature.premisesLease,
        WorkspaceFeature.assetRegister,
        WorkspaceFeature.purchaseAnalytics,
        WorkspaceFeature.foreignCurrencyPurchases,
        WorkspaceFeature.purchaseOrders,
        // #3824 — the goods ledger: what is bought and kept on a shelf; #4561 its goods leave on deliveries.
        WorkspaceFeature.stockManagement, WorkspaceFeature.goodsDelivery,
        // #4169 — lots and expiry on those goods.
        WorkspaceFeature.stockLots,
        // #4171 — a delivery put away into stock.
        WorkspaceFeature.stockReceiving,
        // #4170 — goods taken out for use or as a loss.
        WorkspaceFeature.stockTakeOut,
        // #4294 — reorder points, low-stock alerts and the replenishment list.
        WorkspaceFeature.stockReorder,
        // #4172 — bounded returns and corrections of stock movements.
        WorkspaceFeature.stockReturns,
        // #4172 — counts of stock, approved before they move it.
        WorkspaceFeature.stockCounts,
        // #4295 — scheduled cycle counts; #4537 — a count's coded reasons.
        WorkspaceFeature.stockCycleCounts, WorkspaceFeature.stockCountReasons,
        // #4361 item groups; #4523 shelf labels and price tags.
        WorkspaceFeature.stockItemGroups, WorkspaceFeature.stockLabels,
        // #4362 — RFID tags.
        WorkspaceFeature.stockTags,
        // #4359 — scanning.
        WorkspaceFeature.stockScanning,
        // #4184
        WorkspaceFeature.counterReceipts,
        // #4367
        WorkspaceFeature.counterTillSessions,
        // #4364
        WorkspaceFeature.stockTagReads,
        // #4431
        WorkspaceFeature.stockExpiryReport,
        // #4435
        WorkspaceFeature.stockHandlingUnits,
        // #4373
        WorkspaceFeature.counterOfflineCash,
        // #4442
        WorkspaceFeature.unitsOfMeasure,
        WorkspaceFeature.counterTillLayout, WorkspaceFeature.counterReceiptPrinter, WorkspaceFeature.counterEmbeddedTerminal, WorkspaceFeature.counterCashReasons, WorkspaceFeature.counterStockOnKeys, WorkspaceFeature.tillCategories, WorkspaceFeature.counterTagSales, WorkspaceFeature.counterTseDe, WorkspaceFeature.counterIscaFr, // #4448, #4368, #4466, #4514, #4520, #4530, #4369
      },
    ),
  ],
  SetupProcess.presentation: [
    SetupLevel(
      'basic',
      features: {
        WorkspaceFeature.uniqueMonograms,
      },
    ),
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
  ],
  SetupProcess.operations: [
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
        WorkspaceFeature.memberDataExport, WorkspaceFeature.privacyRecords, // #4534
      },
    ),
    SetupLevel(
      'insight',
      features: {
        WorkspaceFeature.workspaceOverview,
        WorkspaceFeature.decisionSurface,
        WorkspaceFeature.biReportDesigner, WorkspaceFeature.mainActivitiesOrder, // #4620 the main activity first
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
        WorkspaceFeature.workspaceLibrary,
        WorkspaceFeature.instanceWizard,
        WorkspaceFeature.performanceTraces, // #4731 where each form's time goes, for the installation's operator
      },
    ),
  ],
  SetupProcess.assistant: [
    SetupLevel('off', features: {}),
    SetupLevel(
      'on',
      features: {
        WorkspaceFeature.mcpAccess,
        WorkspaceFeature.webMcp,
        WorkspaceFeature.taskRecorder,
        WorkspaceFeature.recordingPrivacy,
      },
    ),
  ],
};

/// A choice of one level per process.
typedef SetupLevelVector = Map<SetupProcess, String>;

/// The quick starts (ADR 0047 §3).
enum SetupPreset { essentiel, standard, complet }

/// Each preset's levels.
const Map<SetupPreset, SetupLevelVector> setupPresets = {
  SetupPreset.essentiel: {
    SetupProcess.bookings: 'simple',
    SetupProcess.community: 'basic',
    SetupProcess.money: 'statements',
    SetupProcess.payments: 'off',
    SetupProcess.tax: 'none',
    SetupProcess.purchases: 'none',
    SetupProcess.presentation: 'basic',
    SetupProcess.operations: 'basic',
    SetupProcess.assistant: 'off',
  },
  SetupPreset.standard: {
    SetupProcess.bookings: 'resources',
    SetupProcess.community: 'organised',
    SetupProcess.money: 'invoices',
    SetupProcess.payments: 'off',
    SetupProcess.tax: 'none',
    SetupProcess.purchases: 'expenses',
    SetupProcess.presentation: 'branded',
    SetupProcess.operations: 'insight',
    SetupProcess.assistant: 'off',
  },
  SetupPreset.complet: {
    SetupProcess.bookings: 'measured',
    SetupProcess.community: 'organised',
    SetupProcess.money: 'invoices',
    SetupProcess.payments: 'online',
    SetupProcess.tax: 'books',
    SetupProcess.purchases: 'full',
    SetupProcess.presentation: 'public',
    SetupProcess.operations: 'advanced',
    SetupProcess.assistant: 'off',
  },
};

/// The rank of [level] within [process]; -1 when it is not one of its levels.
@visibleForTesting
int setupLevelRank(SetupProcess process, String level) =>
    setupLevels[process]!.indexWhere((l) => l.id == level);

/// The features [vector] turns on and off: on up to each chosen level, off
/// above it. A process the vector does not name is left as it is.
({Set<WorkspaceFeature> on, Set<WorkspaceFeature> off}) setupFeatureDelta(
  SetupLevelVector vector,
) {
  final on = <WorkspaceFeature>{};
  final off = <WorkspaceFeature>{};
  for (final MapEntry(key: process, value: chosen) in vector.entries) {
    final rank = setupLevelRank(process, chosen);
    for (final (i, level) in setupLevels[process]!.indexed) {
      (i <= rank ? on : off).addAll(level.features);
    }
  }
  return (on: on, off: off);
}

/// What [vector] lacks: each level whose [SetupLevel.needs] the vector
/// does not meet, as `process.level → process.minimum`.
List<String> setupVectorGaps(SetupLevelVector vector) => [
  for (final MapEntry(key: process, value: chosen) in vector.entries)
    // A level carries the needs of the levels below it: their features are
    // on too.
    for (final level in setupLevels[process]!.take(
      setupLevelRank(process, chosen) + 1,
    ))
      for (final MapEntry(key: needed, value: minimum) in level.needs.entries)
        if (setupLevelRank(needed, vector[needed] ?? '') <
            setupLevelRank(needed, minimum))
          '${process.name}.${level.id} → ${needed.name}.$minimum',
];

/// #3702 — [candidate] (the levels the screen holds, with the [recomputed]
/// processes at their recommended level) checked against the levels' needs: a
/// recomputed level is never set below what a KEPT level needs (money is not
/// lowered under `invoices` while tax stays at `vat`). Returns the vector and,
/// for each process raised, the kept level (`by`, `level`) that holds it there.
({
  SetupLevelVector vector,
  Map<SetupProcess, ({SetupProcess by, String level})> held,
})
holdRecomputedAtNeeds(
  SetupLevelVector candidate,
  Set<SetupProcess> recomputed,
) {
  final vector = {...candidate};
  final held = <SetupProcess, ({SetupProcess by, String level})>{};
  for (final MapEntry(key: process, value: chosen) in candidate.entries) {
    if (recomputed.contains(process)) continue;
    for (final level in setupLevels[process]!.take(
      setupLevelRank(process, chosen) + 1,
    )) {
      for (final MapEntry(key: needed, value: minimum) in level.needs.entries) {
        if (!recomputed.contains(needed)) continue;
        if (setupLevelRank(needed, vector[needed] ?? '') <
            setupLevelRank(needed, minimum)) {
          vector[needed] = minimum;
          held[needed] = (by: process, level: level.id);
        }
      }
    }
  }
  return (vector: vector, held: held);
}
