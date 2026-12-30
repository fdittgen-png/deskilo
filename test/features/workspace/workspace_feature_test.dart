// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Feature resolution: registry defaults, boolean overrides only, and the
// requires hierarchy (effectiveFeatures).
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

/// The features the owner must explicitly activate: adminSeatBlocking
/// (#161), accessorySupplements (#170), onlinePayments (0043), the
/// level-booking pair (0050), the invoice delegation (0060) and badge
/// sign-in (#662).
///
/// The list is short on purpose, and every entry earns its place by
/// being a decision only the owner can make — delegating an admin
/// power, charging money, or (badgeSignIn) turning a shared tablet into
/// a login surface. Shipping any of those ON would make the choice for
/// them silently.
const Set<WorkspaceFeature> defaultOffFeatures = {
  // the wall-tablet terminal: off until a business chooses it, as the server resolves an unchosen one.
  WorkspaceFeature.kioskMode,
  // #4690 — renting out an office or a level to a billing customer: asked for.
  WorkspaceFeature.spaceRental,
  // #4623 — the sales orders: asked for.
  WorkspaceFeature.salesOrders,
  // #4718 — one catalogue of uses: asked for, under the money tab.
  WorkspaceFeature.useCatalogue,
  // #4731 — form timings sent to the installation: asked for.
  WorkspaceFeature.performanceTraces,
  // #4182 — the client records of a business's customers: asked for.
  WorkspaceFeature.clientRecords,
  // An order for a customer met once: asked for, under the sales orders.
  WorkspaceFeature.oneTimeCustomers,
  // #2833 — the person's search of the businesses' availability: the installation's, asked for.
  WorkspaceFeature.availabilitySearch,
  WorkspaceFeature.publicListings,
  // #3630 — classes and appointments: proposed by the studio, salon and practice kinds, asked for elsewhere.
  WorkspaceFeature.sessions,
  // #3633 — what pays for a session is asked for, under the sessions.
  WorkspaceFeature.sessionPasses,
  // #3639 — what a person who booked a session is told is asked for, under the sessions.
  WorkspaceFeature.sessionNotices,
  // #3637 — the appointments in a practitioner's free time are asked for, under the sessions.
  WorkspaceFeature.sessionAppointments,
  // A class joined on request: asked for, proposed by the studio kind.
  WorkspaceFeature.sessionRequests,
  // A room reserved by a practitioner: asked for, proposed by the studio kind.
  WorkspaceFeature.sessionRoomReservations,
  // A price for a room reserved for own work: a business's own choice, and refused without one once it is on.
  WorkspaceFeature.sessionRoomHire,
  // #4620 — which main activity comes first is a business's own choice.
  WorkspaceFeature.mainActivitiesOrder,
  // #4681 — a promotional price is a business's own offer.
  WorkspaceFeature.promotions,
  // #1279 — selling carnets is an offer a workspace makes on purpose.
  WorkspaceFeature.carnets,
  // #1289 — colours are a statement a workspace makes on purpose.
  WorkspaceFeature.workspaceBranding,
  // #1287 — four roles is the product's answer; a fifth is asked for.
  WorkspaceFeature.customRoles,
  WorkspaceFeature.customFields,
  // #1514 — filming mode replaces every person on screen with an
  // invented one. It is switched on for the length of a shoot and off
  // after; a space that starts with it on would show its own members
  // names none of them recognise.
  WorkspaceFeature.recordingPrivacy,
  // #2631 — a meeting room is added to the plan on purpose.
  WorkspaceFeature.meetingRooms,
  // #2631 — a parking is added to the plan on purpose.
  WorkspaceFeature.parking,
  // #2504 — an agent's tools are offered on purpose.
  WorkspaceFeature.webMcp,
  // #2573 — supplier bills are captured on purpose.
  WorkspaceFeature.purchases,
  // #2569 — a lease is recorded on purpose.
  WorkspaceFeature.premisesLease,
  // #2576 — equipment is registered on purpose.
  WorkspaceFeature.assetRegister,
  // #2568 — rented rooms are offered on purpose.
  WorkspaceFeature.externalRooms,
  // #2365 — closing periods is a finance decision.
  WorkspaceFeature.accountingPeriods,
  // #2579 — authoring reports is asked for, never assumed.
  WorkspaceFeature.biReportDesigner,
  // #2582 — the purchase figures are shown on purpose.
  WorkspaceFeature.purchaseAnalytics,
  // #2583 — the overview is asked for, never assumed.
  WorkspaceFeature.workspaceOverview,
  WorkspaceFeature.foreignCurrencyPurchases,
  // #2370 — the systems the books go to are asked for.
  WorkspaceFeature.accountingConnectors,
  // #4532 — keeping the numbers of an accountant's file per issuer is asked for.
  WorkspaceFeature.accountingExportProfiles,
  // #4534 — keeping the retention policies and data stores on record is asked for.
  WorkspaceFeature.privacyRecords,
  // #4533 — keeping who files the VAT returns, dated per country, is asked for.
  WorkspaceFeature.vatFilingProfiles,
  // #4558 — crediting an issued invoice without a month is asked for.
  WorkspaceFeature.invoiceCreditNotes,
  // #4561 — goods leaving on a delivery of their own is asked for; off, they leave at issue.
  WorkspaceFeature.goodsDelivery,
  // #2380 — reading the bank's statements is asked for.
  WorkspaceFeature.bankImport,
  // #2470 — filing a VAT return with the tax authority is asked for.
  WorkspaceFeature.mtdSubmission,
  // #3307 — ordering from suppliers is asked for.
  WorkspaceFeature.purchaseOrders,
  // #3308 — selling passes to guests at the desk is asked for.
  WorkspaceFeature.guestPasses,
  // #3673 — reminders by e-mail are asked for.
  WorkspaceFeature.reminderEmail,
  WorkspaceFeature.invoiceEmail,
  // #3824 — the goods ledger is asked for.
  WorkspaceFeature.stockManagement,
  // #4169 — lots and expiry are asked for.
  WorkspaceFeature.stockLots,
  // #4171 — receiving into stock is asked for.
  WorkspaceFeature.stockReceiving,
  // #4170 — taking goods out is asked for.
  WorkspaceFeature.stockTakeOut,
  WorkspaceFeature.stockReorder,
  WorkspaceFeature.stockReturns,
  WorkspaceFeature.stockCounts,
  WorkspaceFeature.stockCycleCounts,
  WorkspaceFeature.stockItemGroups,
  WorkspaceFeature.stockTags,
  WorkspaceFeature.stockScanning,
  WorkspaceFeature.counterReceipts,
  WorkspaceFeature.counterTillSessions,
  WorkspaceFeature.stockTagReads,
  WorkspaceFeature.stockExpiryReport,
  WorkspaceFeature.stockHandlingUnits,
  WorkspaceFeature.counterOfflineCash,
  WorkspaceFeature.unitsOfMeasure,
  WorkspaceFeature.counterTillLayout,
  WorkspaceFeature.counterReceiptPrinter,
  WorkspaceFeature.counterEmbeddedTerminal,
  // #4514 — editing the cash reasons is asked for; the till reads them anyway.
  WorkspaceFeature.counterCashReasons,
  // #4523 — printing shelf labels and price tags is asked for.
  WorkspaceFeature.stockLabels,
  // #4520 — the stock on the till keys is asked for.
  WorkspaceFeature.counterStockOnKeys,
  // #4530 — editing the till categories is asked for; the till reads them anyway.
  WorkspaceFeature.tillCategories,
  // #4372 — the till's NFC reader and batch tags are asked for; a piece sells by its tag anyway.
  WorkspaceFeature.counterTagSales,
  // #4369 — a German till's TSE is asked for, under till sessions.
  WorkspaceFeature.counterTseDe,
  // #4371 — a French till's journal is asked for, under till sessions.
  WorkspaceFeature.counterIscaFr,
  // #4537 — a count's coded reason is asked for, under the counts.
  WorkspaceFeature.stockCountReasons,
  // #4165 — a customer invoice without a member-month is asked for.
  WorkspaceFeature.standaloneInvoicing,
  // #1598 — renaming the gear a member sees is asked for, never
  // assumed: a space that is happy with Réglages is not changed under
  // its members' feet.
  WorkspaceFeature.memberAccountMenu,
  // #1607 — opening the workspace to a machine is asked for, never
  // assumed: availability of the MCP interface is a decision, and even
  // then it authorizes nobody.
  WorkspaceFeature.mcpAccess,
  // #1277 — renaming the product's words is asked for, never assumed:
  // a space that keeps the product's vocabulary is not shown a control
  // for changing it.
  WorkspaceFeature.workspaceVocabulary,
  // #1274 — generating a year of closure days changes what a
  // subscription includes, so it is asked for and never assumed.
  WorkspaceFeature.publicHolidays,
  WorkspaceFeature.adminSeatBlocking,
  WorkspaceFeature.accessorySupplements,
  WorkspaceFeature.onlinePayments,
  WorkspaceFeature.levelBooking,
  WorkspaceFeature.adminLevelAssign,
  WorkspaceFeature.adminInvoicing,
  WorkspaceFeature.autoCheckInOut,
  WorkspaceFeature.badgeSignIn,
  // #914 — narrowing WHO administers a managed profile is opt-in: the
  // rule nobody narrowed is what #887 already did, so a space that
  // never needs to restrict anything is not shown the control.
  WorkspaceFeature.managedProfileAccess,
  // #925 — the numbering screen is opt-in; the numbers are drawn either way.
  WorkspaceFeature.numberSequences,
  // #934 — the status view and the guided repartition are opt-in.
  WorkspaceFeature.workspaceStatus,
  WorkspaceFeature.expenseRepartitionWizard,
  // #945 — a second address is opt-in.
  WorkspaceFeature.multiSite,
  WorkspaceFeature.vatGroups,
  WorkspaceFeature.vatRateHistory,
  WorkspaceFeature.vatCounterparty,
  // #1110 — how each member got here. New information about real
  // people, so a workspace decides to show it rather than finding it
  // already there on the members it already had.
  WorkspaceFeature.memberOrigin,
  // #1119 — the environment question on an invitation. A workspace with
  // no twin has nothing to choose between, and the sheet is one people
  // already know.
  WorkspaceFeature.memberEnvironments,
  // #1120 — sharing a floor plan is asked for, never assumed.
  WorkspaceFeature.workspaceLibrary,
  // #1247 — the decision surface sits BESIDE the alerts face rather
  // than replacing it, and two places that rank the same requests will
  // disagree the week somebody adds a row to one of them. Shipping it
  // ON would settle that by implication; off, the question stays a
  // question until an owner answers it.
  WorkspaceFeature.decisionSurface,
  // #2051 — importing holidays from an open-data source writes closure
  // days, like publicHolidays: asked for, never assumed.
  WorkspaceFeature.holidayImport,
  // #1918 — a management figure is asked for, never assumed.
  WorkspaceFeature.capacityKpi,
  // #1869 — who keeps the official books is a finance decision.
  WorkspaceFeature.accountingBook,
  // #1865 — recording a task is offered deliberately, never by default.
  WorkspaceFeature.taskRecorder,
  // #1835 — a space admits guests deliberately, never by default.
  WorkspaceFeature.guestParticipation,
  // #4164 — billing customers are asked for: a business that invoices only
  // its members never sees them.
  WorkspaceFeature.billingCustomers,
  // #4166 — quotes are asked for, under invoicing.
  WorkspaceFeature.customerQuotes,
  // #4178 — following an ordered service is asked for.
  WorkspaceFeature.serviceFulfilment,
  // Freelance teachers’ fees: asked for.
  WorkspaceFeature.sessionFreelanceFees,
  // Absences: asked for.
  WorkspaceFeature.memberAbsences,
  // Employment terms: asked for.
  WorkspaceFeature.employees,
  // Project schedule: asked for.
  WorkspaceFeature.projectSchedule,
  WorkspaceFeature.projectTime,
  // Milestones of a project: asked for.
  WorkspaceFeature.projectMilestones,
  WorkspaceFeature.stockRecipes,
  // Delivery charges: asked for.
  WorkspaceFeature.deliveryCharges,
  // Customers' own codes: asked for.
  WorkspaceFeature.customerItemCodes,
  // Orders with linked businesses: asked for.
  WorkspaceFeature.interWorkspaceOrders,
  // Businesses on other servers: asked for.
  WorkspaceFeature.businessesOnOtherServers,
  // Date and time of a test business: asked for.
  WorkspaceFeature.systemDate,
};

/// #2566 — what a key nobody has chosen resolves to: a core feature that
/// ships ON. A platform feature is asked for, never assumed.
final Set<WorkspaceFeature> registryDefaults = {
  for (final e in featureManifest.values)
    if (e.tier == FeatureTier.core && e.defaultOn) e.feature,
};

void main() {
  _existingWorkspacesUnmoved();

  test(
      'manifest covers every feature; only adminSeatBlocking, '
      'accessorySupplements, onlinePayments, levelBooking, '
      'adminLevelAssign, adminInvoicing, autoCheckInOut and badgeSignIn '
      'default OFF', () {
    expect(featureManifest.keys, containsAll(WorkspaceFeature.values));
    for (final entry in featureManifest.values) {
      expect(
        entry.defaultOn,
        !defaultOffFeatures.contains(entry.feature),
        reason: '${entry.feature} default',
      );
    }
  });

  test('empty flags resolve to all registry defaults', () {
    expect(resolveEnabledFeatures(const {}), registryDefaults);
  });

  test('a stored false override disables exactly that feature', () {
    final enabled = resolveEnabledFeatures(const {'moneyTab': false});

    expect(enabled.contains(WorkspaceFeature.moneyTab), isFalse);
    expect(
      enabled,
      registryDefaults.toSet()..remove(WorkspaceFeature.moneyTab),
    );
  });

  test('a stored true override enables the default-OFF features '
      '(#161, #170, 0043, 0050, 0060, #662)', () {
    final enabled = resolveEnabledFeatures({
      // #2566 — the platform features that ship on are stated, not inherited.
      ...platformFeaturesOnByDefault,
      'adminSeatBlocking': true,
      'accessorySupplements': true,
      'onlinePayments': true,
      'levelBooking': true,
      'adminLevelAssign': true,
      'adminInvoicing': true,
      'autoCheckInOut': true,
      'kioskMode': true,
      'badgeSignIn': true,
      'managedProfileAccess': true,
      'numberSequences': true,
      'workspaceStatus': true,
      'expenseRepartitionWizard': true,
      'multiSite': true,
      'vatGroups': true,
      'vatRateHistory': true,
      'vatCounterparty': true,
      'memberOrigin': true,
      'memberEnvironments': true,
      'workspaceLibrary': true,
      'publicHolidays': true,
      'workspaceVocabulary': true,
      'carnets': true,
      'workspaceBranding': true,
      'customRoles': true,
      'customFields': true,
      'decisionSurface': true,
      'recordingPrivacy': true,
      'memberAccountMenu': true,
      'mcpAccess': true,
      'publicListings': true,
      'holidayImport': true,
      'capacityKpi': true,
      'accountingBook': true,
      'taskRecorder': true,
      'meetingRooms': true,
      'parking': true,
      'webMcp': true,
      'purchases': true,
      'premisesLease': true,
      'assetRegister': true,
      'externalRooms': true,
      'accountingPeriods': true,
      'biReportDesigner': true,
      'purchaseAnalytics': true,
      'workspaceOverview': true,
      'personalShell': true,
      'foreignCurrencyPurchases': true,
      'accountingConnectors': true,
      'bankImport': true,
      'mtdSubmission': true,
      'purchaseOrders': true,
      'guestPasses': true,
      'reminderEmail': true,
      'invoiceEmail': true,
      'kioskEnrolment': true,
      'guestParticipation': true,
      'stockManagement': true,
      'stockLots': true,
      'stockReceiving': true,
      'stockTakeOut': true,
      'stockReorder': true,
      'stockReturns': true,
      'stockCounts': true,
      'stockCycleCounts': true,
      'stockItemGroups': true,
      'stockTags': true,
      'stockScanning': true,
      'counterReceipts': true,
      'counterTillSessions': true,
      'stockTagReads': true,
      'stockExpiryReport': true,
      'stockHandlingUnits': true,
      'counterOfflineCash': true,
      'unitsOfMeasure': true,
      'counterTillLayout': true,
      'counterReceiptPrinter': true,
      'counterEmbeddedTerminal': true,
      'counterCashReasons': true,
      'stockLabels': true,
      'counterStockOnKeys': true,
      'tillCategories': true,
      'counterTagSales': true,
      'counterTseDe': true,
      'counterIscaFr': true,
      'stockCountReasons': true,
      'accountingExportProfiles': true,
      'privacyRecords': true,
      'vatFilingProfiles': true,
      'invoiceCreditNotes': true,
      'sessions': true, // #3630
      'sessionPasses': true, // #3633
      'sessionNotices': true, // #3639
      'sessionAppointments': true, // #3637
      'sessionRequests': true,
      'sessionRoomReservations': true,
      'sessionRoomHire': true,
      'mainActivitiesOrder': true, // #4620
      'promotions': true, // #4681
      'spaceRental': true, // #4690
      'salesOrders': true, // #4623
      'useCatalogue': true, // #4718
      'performanceTraces': true, // #4731
      'clientRecords': true, // #4182
      'oneTimeCustomers': true,
      'availabilitySearch': true, // #2833
      'goodsDelivery': true,
      'standaloneInvoicing': true,
      'billingCustomers': true,
      'customerQuotes': true,
      'serviceFulfilment': true,
      'sessionFreelanceFees': true,
      'memberAbsences': true,
      'employees': true,
      'projectSchedule': true,
      'projectTime': true,
      'projectMilestones': true,
      'stockRecipes': true,
      'deliveryCharges': true,
      'customerItemCodes': true,
      'interWorkspaceOrders': true,
      'businessesOnOtherServers': true,
      'systemDate': true,
    });

    expect(enabled.contains(WorkspaceFeature.adminSeatBlocking), isTrue);
    expect(enabled.contains(WorkspaceFeature.accessorySupplements), isTrue);
    expect(enabled.contains(WorkspaceFeature.onlinePayments), isTrue);
    expect(enabled.contains(WorkspaceFeature.levelBooking), isTrue);
    expect(enabled.contains(WorkspaceFeature.adminLevelAssign), isTrue);
    expect(enabled.contains(WorkspaceFeature.adminInvoicing), isTrue);
    expect(enabled.contains(WorkspaceFeature.autoCheckInOut), isTrue);
    expect(enabled.contains(WorkspaceFeature.badgeSignIn), isTrue);
    // Every default-OFF feature turned on = the whole registry. If this
    // set ever falls short, a feature was added without a home in
    // defaultOffFeatures above.
    expect(enabled, WorkspaceFeature.values.toSet());
  });

  test('an explicit true override keeps the feature on', () {
    final enabled = resolveEnabledFeatures(
      const {'calendarTab': true, 'services': false},
    );

    expect(enabled.contains(WorkspaceFeature.calendarTab), isTrue);
    expect(enabled.contains(WorkspaceFeature.services), isFalse);
  });

  test('unknown keys and non-boolean values are ignored', () {
    final enabled = resolveEnabledFeatures(const {
      'hologramDesk': false, // a future client's flag
      'pdfExport': 'nope', // malformed value
      'eventsTab': false,
    });

    expect(enabled.contains(WorkspaceFeature.pdfExport),
        registryDefaults.contains(WorkspaceFeature.pdfExport));
    expect(enabled.contains(WorkspaceFeature.eventsTab), isFalse);
    expect(
      enabled,
      registryDefaults.toSet()..remove(WorkspaceFeature.eventsTab),
    );
  });

  group('feature hierarchy (effectiveFeatures)', () {
    test('a child is EFFECTIVE only while its parent is on', () {
      final raw = resolveEnabledFeatures(const {
        'kioskMode': false,
        'nfcBadges': true,
      });
      // nfcBadges stays in the RAW set (its own flag is stored on)…
      expect(raw.contains(WorkspaceFeature.nfcBadges), isTrue);
      // …but drops from the EFFECTIVE set with its parent.
      final effective = effectiveFeatures(raw);
      expect(effective.contains(WorkspaceFeature.kioskMode), isFalse);
      expect(effective.contains(WorkspaceFeature.nfcBadges), isFalse);
    });

    test('money children ride the money tab', () {
      final effective = effectiveFeatures(resolveEnabledFeatures(const {
        'moneyTab': false,
        'services': true,
        'onlinePayments': true,
      }));
      expect(effective.contains(WorkspaceFeature.services), isFalse);
      expect(effective.contains(WorkspaceFeature.onlinePayments), isFalse);
    });

    test('the stored child choice SURVIVES a parent off/on cycle', () {
      // Parent off: child ineffective but still raw-on.
      final off = resolveEnabledFeatures(const {
        'membersDirectory': false,
        'whatsappIntegration': true,
      });
      expect(off.contains(WorkspaceFeature.whatsappIntegration), isTrue);
      // Parent back on: the child returns exactly as stored.
      final on = effectiveFeatures(resolveEnabledFeatures(const {
        'membersDirectory': true,
        'whatsappIntegration': true,
      }));
      expect(on.contains(WorkspaceFeature.whatsappIntegration), isTrue);
    });

    test('every declared dependency points at a registered feature and '
        'the graph has no cycles', () {
      for (final entry in featureManifest.values) {
        var current = entry.requires;
        final seen = <WorkspaceFeature>{entry.feature};
        while (current != null) {
          expect(featureManifest.containsKey(current), isTrue);
          expect(seen.add(current), isTrue,
              reason: 'dependency cycle at ${entry.feature}');
          current = featureManifest[current]!.requires;
        }
      }
    });
  });

  group('#800 — dependencies activate with the feature that needs them', () {
    test('the requirement chain reads upwards, nearest parent first', () {
      // badgeSignIn needs nfcBadges, which needs kioskMode; the terminal is a
      // root since it serves places or sessions, so the chain ends there.
      expect(
        requirementChain(WorkspaceFeature.badgeSignIn),
        [
          WorkspaceFeature.nfcBadges,
          WorkspaceFeature.kioskMode,
        ],
      );
      expect(requirementChain(WorkspaceFeature.moneyTab), isEmpty);
    });

    test('switching a deep child ON brings its whole chain', () {
      final flags = featureFlagsToggleDelta(
        feature: WorkspaceFeature.badgeSignIn,
        value: true,
      );
      expect(flags[WorkspaceFeature.badgeSignIn], isTrue);
      expect(flags[WorkspaceFeature.nfcBadges], isTrue);
      expect(flags[WorkspaceFeature.kioskMode], isTrue);
      // Nothing ELSE is touched: a cascade goes up, never sideways.
      expect(flags.containsKey(WorkspaceFeature.moneyTab), isFalse);
    });

    test('switching a parent OFF keeps its dependants stored', () {
      // They are already ineffective; erasing the choices would make the
      // owner rebuild the subtree by hand after switching the parent on.
      const raw = {
        WorkspaceFeature.kioskMode,
        WorkspaceFeature.nfcBadges,
        WorkspaceFeature.badgeSignIn,
      };
      // The server merges the delta onto the stored row.
      final flags = {
        for (final f in raw) f: true,
        ...featureFlagsToggleDelta(
          feature: WorkspaceFeature.kioskMode,
          value: false,
        ),
      };
      expect(flags[WorkspaceFeature.kioskMode], isFalse);
      expect(flags[WorkspaceFeature.nfcBadges], isTrue);
      expect(effectiveFeatures(
        {for (final e in flags.entries) if (e.value) e.key},
      ), isNot(contains(WorkspaceFeature.nfcBadges)));
    });

    test('the UI can name what a switch would bring with it', () {
      expect(
        alsoEnabledWith(
          raw: const {
            WorkspaceFeature.placeBooking,
            WorkspaceFeature.kioskMode,
          },
          feature: WorkspaceFeature.badgeSignIn,
        ),
        [WorkspaceFeature.nfcBadges],
      );
      expect(
        alsoEnabledWith(
          raw: const {
            WorkspaceFeature.placeBooking,
            WorkspaceFeature.kioskMode,
            WorkspaceFeature.nfcBadges,
          },
          feature: WorkspaceFeature.badgeSignIn,
        ),
        isEmpty,
      );
    });

    test('dependants of a feature are its whole subtree', () {
      final money = dependentFeatures(WorkspaceFeature.moneyTab);
      expect(money, contains(WorkspaceFeature.invoicing));
      // Grandchildren too — dunning hangs off invoicing.
      expect(money, contains(WorkspaceFeature.dunning));
      expect(money, contains(WorkspaceFeature.paymentReminders));
    });

    test('the money features hang off the Finances tab, none stranded', () {
      // #800 — these three read finances and were roots, so an owner
      // could switch the Finances tab off and leave them "on".
      for (final feature in [
        WorkspaceFeature.financeFaces,
        WorkspaceFeature.memberReports,
        WorkspaceFeature.dataAccessLog,
      ]) {
        expect(requirementChain(feature), contains(WorkspaceFeature.moneyTab),
            reason: '${feature.name} needs the Finances tab');
      }
    });

    test('no feature requires itself, directly or through a cycle', () {
      for (final feature in WorkspaceFeature.values) {
        expect(requirementChain(feature), isNot(contains(feature)),
            reason: feature.name);
      }
    });
  });
}

// #1063 — the tier split, and what it does to a workspace that already
// exists. #2566 supersedes the "no existing workspace moves" half: a key
// absent from the stored flags now resolves like a new workspace stores
// it (core on, platform off); a STORED choice is never touched.
//
// The whole design rests on WHERE the tier is applied. It decides what
// `defaultFeatureFlagsForNewWorkspace` writes at CREATION, and nothing
// else. Resolution is untouched, so a workspace created before this
// keeps resolving its stored flags against the registry defaults exactly
// as it always did.
//
// Had the tier been applied in resolution instead, it would have reached
// backwards into every live workspace the moment it shipped and switched
// sixty-four features off in spaces that were using them. That is a
// data-loss bug wearing a feature flag, and these are the tests that
// would have caught it.
void _existingWorkspacesUnmoved() {
  test('an OLD workspace with no stored flags resolves like a new one (#2566)',
      () {
    final resolved = resolveEnabledFeatures(const {});
    expect(resolved, registryDefaults);
    expect(resolved, resolveEnabledFeatures(defaultFeatureFlagsForNewWorkspace()),
        reason: 'a key nobody chose is what a new workspace would store');
    // A core feature stays on, a platform one that ships "on" is not
    // switched on behind the owner's back.
    expect(resolved.contains(WorkspaceFeature.invoicing), isTrue);
    expect(resolved.contains(WorkspaceFeature.reportDesigner), isFalse);
  });

  test('an OLD workspace that stored a platform feature keeps it', () {
    final resolved = resolveEnabledFeatures(const {
      'moneyTab': true,
      'invoicing': true,
      'vatManagement': true,
      'vatGroups': true,
    });
    expect(resolved.contains(WorkspaceFeature.vatGroups), isTrue,
        reason: 'a space that deliberately switched this on must not lose '
            'it because a later release decided it was platform');
  });

  test('a NEW workspace is created with Core only', () {
    final resolved =
        resolveEnabledFeatures(defaultFeatureFlagsForNewWorkspace());
    expect(resolved.contains(WorkspaceFeature.calendarTab), isTrue);
    expect(resolved.contains(WorkspaceFeature.membersDirectory), isTrue);
    expect(resolved.contains(WorkspaceFeature.invoicing), isTrue);
    // And not the ERP end of the registry.
    expect(resolved.contains(WorkspaceFeature.vatGroups), isFalse);
    expect(resolved.contains(WorkspaceFeature.deployments), isFalse);
    expect(resolved.contains(WorkspaceFeature.reportLayouts), isFalse);
    expect(resolved.contains(WorkspaceFeature.kioskMode), isFalse);
  });

  test('turning a platform feature on afterwards still works', () {
    final flags = {
      ...defaultFeatureFlagsForNewWorkspace(),
      'vatManagement': true,
      'vatGroups': true,
    };
    final resolved = resolveEnabledFeatures(flags);
    expect(resolved.contains(WorkspaceFeature.vatGroups), isTrue);
  });
}
