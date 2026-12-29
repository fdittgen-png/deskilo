// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3704 (configuration C3, ADR 0054 §5) -- an addition: an independent capability beside the levels of its process.
// A level is a true progression inside a process; an addition is switched on or off on its own, once its process has
// reached the level it needs. Each takes its features out of the level that bundled them, so a level brings what its
// name says and nothing else: invoices no classes, purchases no till. The app and the server read the same table. What a
// business has switched on is stored per feature, so an addition that is on stays on whatever the table says.
import 'setup_process.dart';
import 'workspace_feature.dart';

/// One addition of a process: what the setup assistant switches whole beside the levels, in the app and, through
/// `setup_level_catalogue()`, on the server.
class SetupAddition {
  const SetupAddition(
    this.id, {
    required this.process,
    required this.features,
    required this.needs,
    this.orFeature,
    this.forPlaces = false,
  });

  /// Stable id (`door_tablet`, `payment_reminders`, ...); the same id a journey, a file and a template store.
  final String id;
  final SetupProcess process;

  /// What it switches on.
  final Set<WorkspaceFeature> features;

  /// The level of [process] it needs at least.
  final String needs;

  /// A feature that stands in for [needs] while it is on after the change: the door tablet checks people in to places
  /// or to sessions, so a business with sessions on is offered it without booking places. Null: [needs] alone decides.
  final WorkspaceFeature? orFeature;

  /// Whether it is about people coming to a place: a quick start leaves it out in a business that books no places.
  final bool forPlaces;
}

/// The version of the levels and additions table; a journey and a file record the one they were written against.
/// Version 3 is the one whose levels list their own features only.
const setupAdditionsCatalogueVersion = 3;

/// Every addition, in the order the guide names them.
final List<SetupAddition> setupAdditions = [
  const SetupAddition(
    'door_tablet',
    process: SetupProcess.bookings,
    needs: 'simple',
    orFeature: WorkspaceFeature.sessions,
    forPlaces: true,
    features: {
      WorkspaceFeature.kioskMode,
      WorkspaceFeature.kioskMemberPhotos,
      WorkspaceFeature.kioskEnrolment,
      WorkspaceFeature.qrBadges,
      WorkspaceFeature.nfcBadges,
      WorkspaceFeature.badgeSignIn,
    },
  ),
  const SetupAddition(
    'payment_reminders',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {
      WorkspaceFeature.paymentReminders,
      WorkspaceFeature.dunning,
      WorkspaceFeature.reminderEmail,
    },
  ),
  const SetupAddition(
    'carnets',
    process: SetupProcess.money,
    needs: 'invoices',
    forPlaces: true,
    features: {WorkspaceFeature.carnets},
  ),
  const SetupAddition(
    'guest_passes',
    process: SetupProcess.money,
    needs: 'invoices',
    forPlaces: true,
    features: {WorkspaceFeature.guestPasses},
  ),
  const SetupAddition(
    'report_design',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {
      WorkspaceFeature.reportDesignExchange,
      WorkspaceFeature.reportTexts,
      WorkspaceFeature.reportLayouts,
      WorkspaceFeature.reportDesigner,
      // the manifest makes the letter standard a child of the layouts: it goes with them
      WorkspaceFeature.letterStandard,
    },
  ),
  SetupAddition(
    'stock',
    process: SetupProcess.purchases,
    needs: 'expenses',
    features: _stockAdditionFeatures(),
  ),
  const SetupAddition(
    'sessions',
    process: SetupProcess.money,
    needs: 'statements',
    features: {
      WorkspaceFeature.sessions,
      WorkspaceFeature.sessionPasses,
      WorkspaceFeature.sessionNotices,
      WorkspaceFeature.sessionAppointments,
      WorkspaceFeature.sessionRequests,
    },
  ),
  const SetupAddition(
    'teachers',
    process: SetupProcess.money,
    needs: 'statements',
    features: {
      WorkspaceFeature.sessionRoomReservations,
      WorkspaceFeature.sessionRoomHire,
      WorkspaceFeature.sessionFreelanceFees,
    },
  ),
  const SetupAddition(
    'member_invoices',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {
      WorkspaceFeature.usageReport,
      WorkspaceFeature.useCatalogue,
      WorkspaceFeature.subscriptionInvoices,
      WorkspaceFeature.usageInvoices,
      WorkspaceFeature.usageRecords,
      WorkspaceFeature.memberPaymentTerms,
      WorkspaceFeature.settlementFold,
      WorkspaceFeature.expenseRepartition,
      WorkspaceFeature.expenseRepartitionWizard,
    },
  ),
  const SetupAddition(
    'quotes',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {WorkspaceFeature.customerQuotes},
  ),
  const SetupAddition(
    'orders',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {
      WorkspaceFeature.salesOrders,
      WorkspaceFeature.oneTimeCustomers,
      WorkspaceFeature.deliveryCharges,
      WorkspaceFeature.customerItemCodes,
      WorkspaceFeature.interWorkspaceOrders,
      WorkspaceFeature.businessesOnOtherServers,
    },
  ),
  const SetupAddition(
    'projects',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {
      WorkspaceFeature.serviceFulfilment,
      WorkspaceFeature.projectSchedule,
      WorkspaceFeature.projectTime,
      WorkspaceFeature.projectMilestones,
    },
  ),
  const SetupAddition(
    'till',
    process: SetupProcess.money,
    needs: 'invoices',
    features: {
      WorkspaceFeature.counterReceipts,
      WorkspaceFeature.counterTillSessions,
      WorkspaceFeature.counterOfflineCash,
      WorkspaceFeature.counterTillLayout,
      WorkspaceFeature.counterReceiptPrinter,
      WorkspaceFeature.counterEmbeddedTerminal,
      WorkspaceFeature.counterCashReasons,
      WorkspaceFeature.counterStockOnKeys,
      WorkspaceFeature.tillCategories,
      WorkspaceFeature.counterTagSales,
      WorkspaceFeature.counterTseDe,
      WorkspaceFeature.counterIscaFr,
    },
  ),
  const SetupAddition(
    'premises',
    process: SetupProcess.purchases,
    needs: 'full',
    features: {
      WorkspaceFeature.premisesLease,
      WorkspaceFeature.assetRegister,
    },
  ),
  const SetupAddition(
    'sites',
    process: SetupProcess.operations,
    needs: 'basic',
    features: {WorkspaceFeature.multiSite},
  ),
  const SetupAddition(
    'client_records',
    process: SetupProcess.community,
    needs: 'basic',
    features: {WorkspaceFeature.clientRecords},
  ),
  const SetupAddition(
    'staff',
    process: SetupProcess.community,
    needs: 'basic',
    features: {
      WorkspaceFeature.employees,
      WorkspaceFeature.memberAbsences,
    },
  ),
];

/// The stock addition: `stockManagement` and every feature whose parent chain reaches it, read from the manifest (a
/// stock child joins by its own manifest entry, never by a list here).
Set<WorkspaceFeature> _stockAdditionFeatures() {
  bool reaches(WorkspaceFeature f) {
    for (WorkspaceFeature? p = f; p != null; p = featureManifest[p]?.requires) {
      if (p == WorkspaceFeature.stockManagement) return true;
    }
    return false;
  }

  return {
    for (final f in WorkspaceFeature.values)
      if (reaches(f)) f,
  };
}

/// The addition named [id]; null for one this app does not know (it stays visible as unsupported, never read as off).
SetupAddition? setupAdditionOf(String id) {
  for (final a in setupAdditions) {
    if (a.id == id) return a;
  }
  return null;
}
