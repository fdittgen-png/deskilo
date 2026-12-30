// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2867 — the setup steps hold together with the rest of the app: every
// step reads in all five languages, opens a route the router registers,
// and the features the levels turn on are counted against the steps that
// set them up. The count is a ratchet: it may only fall, so a level
// feature added without a step shows up as one more.
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/setup_step_reach.dart';
import 'package:deskilo/features/workspace/domain/setup_steps.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/dictionary_labels.dart';
import 'package:flutter_test/flutter_test.dart';

/// Level features no step reaches, on 2026-10-25: none. Every one is a
/// step's own, taken in by a step's page, or a switch with nothing to set
/// up (#2871, `setup_step_reach.dart`). It stays at zero.
const _withoutStepBaseline = 0;

/// Level features that are a switch with nothing to set up: once the
/// level turns them on they work, or each person chooses for themselves
/// (#2871). Every other level feature is a step's own or taken in by a
/// step's page (`setupStepTakesIn`).
const _switches = <WorkspaceFeature>{
  // #4731 — form timings: on, the app measures and sends; their limits are the installation's settings, not a
  // business's step.
  WorkspaceFeature.performanceTraces,
  // #4718 — the catalogue page reads what the pricing pages already set up: nothing to set up of its own.
  WorkspaceFeature.useCatalogue,
  // #4620 — which main activity comes first: on, each role keeps its order
  // until the business picks one in the settings; nothing to set up.
  WorkspaceFeature.mainActivitiesOrder,
  // #4621 — the summary of several businesses: where a person opens, nothing to set up.
  WorkspaceFeature.businessesSummary,
  // #3610 — search and keys: how the app is driven, nothing to set up.
  WorkspaceFeature.quickSearch,
  // #4004 — the organisation: an owner makes one from the head business
  // when a house abroad is added (#4005); the switch sets nothing up.
  WorkspaceFeature.organisation,
  // #4164 — the billing customers: the screen is where they are added and
  // edited, in the money area; the switch sets nothing up.
  WorkspaceFeature.billingCustomers,
  // #4166 — customer quotes: their screens (cut 2) are where a quote is made
  // and decided, in the money area; the switch sets nothing up.
  WorkspaceFeature.customerQuotes,
  // #4623 — sales orders: their screens are where an order is taken,
  // confirmed and amended, in the money area; the switch sets nothing up.
  WorkspaceFeature.salesOrders,
  // One-time customers: the order's editor is where one is entered; the switch sets nothing up.
  WorkspaceFeature.oneTimeCustomers,
  // #4178 — service fulfilment: its screens are where an engagement is opened
  // and followed, in the money area; the switch sets nothing up.
  WorkspaceFeature.serviceFulfilment,
  // #4523 — shelf labels and price tags: the format is chosen on a group or an
  // item and the labels are printed from the items; the switch sets nothing up.
  WorkspaceFeature.stockLabels,
  // #3824 — the goods ledger opens itself when switched on (its places and
  // the opening of each count); its places and items are set up on the
  // stock screens of #3823, not in the setup guide.
  WorkspaceFeature.stockManagement,
  // #4169 — lots and expiry on those goods are asked for on the item's own
  // stock settings, not in the setup guide.
  WorkspaceFeature.stockLots,
  // #4171 — receiving a delivery into stock is asked for on the order's own
  // receipt pane, not in the setup guide.
  WorkspaceFeature.stockReceiving,
  // #4170 — taking goods out is asked for on the stock screens, not in the setup guide.
  WorkspaceFeature.stockTakeOut,
  // what an item is made of is said on the item's page, not in the setup guide
  WorkspaceFeature.stockRecipes,
  // #4294 — reorder points are asked for on the stock screens, not in the setup guide.
  WorkspaceFeature.stockReorder,
  // #4172 — returns and corrections are asked for on the stock screens, not in the setup guide.
  WorkspaceFeature.stockReturns,
  // #4172 — counts are asked for on the stock screens, not in the setup guide.
  WorkspaceFeature.stockCounts,
  // #4295 — cycle counts are asked for on the stock screens, not in the setup guide.
  WorkspaceFeature.stockCycleCounts,
  // #4361 — asked for on its own screens, not in the setup guide.
  WorkspaceFeature.stockItemGroups,
  // #4362 — RFID tags are asked for on the stock screens, not in the setup guide.
  WorkspaceFeature.stockTags,
  // #4359 — scanning is asked for on the stock screens, not in the setup guide.
  WorkspaceFeature.stockScanning,
  // #4184 — asked for on its own screens, not in the setup guide.
  WorkspaceFeature.counterReceipts,
  // #4367 — asked for on its own screens, not in the setup guide.
  WorkspaceFeature.counterTillSessions,
  // #4364 — asked for on its own screens, not in the setup guide.
  WorkspaceFeature.stockTagReads,
  // #4431 — asked for on its own screen, not in the setup guide.
  WorkspaceFeature.stockExpiryReport,
  // #4435 — asked for on its own screens, not in the setup guide.
  WorkspaceFeature.stockHandlingUnits,
  // #4373 — asked for on the till, not in the setup guide.
  WorkspaceFeature.counterOfflineCash,
  // #4442 — asked for in Settings, not in the setup guide.
  WorkspaceFeature.unitsOfMeasure,
  // #4448 — asked for on the till drawer, not in the setup guide.
  WorkspaceFeature.counterTillLayout,
  // #4368 — asked for at the till, where its device's printer is set.
  WorkspaceFeature.counterReceiptPrinter,
  // #4466 — asked for where a till board is connected (Settings › Devices).
  WorkspaceFeature.counterEmbeddedTerminal,
  // #4514 — the cash reasons are named on Master data, beside the tills.
  WorkspaceFeature.counterCashReasons,
  // #4520 — the item's till setting is in its till section; nothing to set up.
  WorkspaceFeature.counterStockOnKeys,
  // #4530 — the till categories are named on Master data, beside the tills.
  WorkspaceFeature.tillCategories,
  // #4372 — the till reads the tags the stock already binds; nothing to set up.
  WorkspaceFeature.counterTagSales,
  // #4369 — the TSE is connected on the till drawer, by the owner, with the secrets fiskaly gave them; not in the questionnaire.
  WorkspaceFeature.counterTseDe,
  // #4371 — the journal is turned on in Features; its key is made by the signer, its closes are made on the till drawer.
  WorkspaceFeature.counterIscaFr,
  // #4537 — a count's reasons are the cash reasons on Master data; nothing to set up.
  WorkspaceFeature.stockCountReasons,
  // #4561 — a delivery is made from its invoice or quote; nothing to set up.
  WorkspaceFeature.goodsDelivery,
  // #4534 — the retention policies and data stores are kept on Master data, each optional; nothing to set up.
  WorkspaceFeature.privacyRecords,
  // Booking and the plan read what is already set up.
  WorkspaceFeature.seriesBooking,
  WorkspaceFeature.seatDayTimeline,
  WorkspaceFeature.calendarFileExport,
  WorkspaceFeature.autoCheckInOut,
  WorkspaceFeature.capacityKpi,
  WorkspaceFeature.singleRoomLevelNames,
  WorkspaceFeature.planMemberPhotos,
  WorkspaceFeature.uniqueMonograms,
  // Owner delegations: the switch is the decision.
  WorkspaceFeature.bookForOthers,
  WorkspaceFeature.adminLevelAssign,
  WorkspaceFeature.adminSeatBlocking,
  WorkspaceFeature.adminInvoicing,
  // The community, the calendar and the messenger as members use them.
  WorkspaceFeature.membersDirectory,
  WorkspaceFeature.personalInfo,
  WorkspaceFeature.memberPage,
  WorkspaceFeature.memberOrigin,
  WorkspaceFeature.guestParticipation,
  WorkspaceFeature.whatsappIntegration,
  WorkspaceFeature.calendarTab,
  WorkspaceFeature.calendarHub,
  WorkspaceFeature.calendarViews,
  WorkspaceFeature.calendarValidations,
  WorkspaceFeature.eventsTab,
  WorkspaceFeature.notificationGrouping,
  WorkspaceFeature.messagesHub,
  WorkspaceFeature.richMessageRefs,
  WorkspaceFeature.messageGestures,
  WorkspaceFeature.messageForwarding,
  WorkspaceFeature.messageMentions,
  WorkspaceFeature.captureProtection,
  // Money read and worked through, from what pricing and invoicing hold.
  WorkspaceFeature.dataAccessLog,
  WorkspaceFeature.financeFaces,
  WorkspaceFeature.memberReports,
  WorkspaceFeature.workspaceStatus,
  WorkspaceFeature.usageReport,
  WorkspaceFeature.usageRecords,
  WorkspaceFeature.invoiceSettlement,
  WorkspaceFeature.invoiceJourney,
  WorkspaceFeature.invoicingWizard,
  WorkspaceFeature.settlementFold,
  // The app's own surfaces and each person's preferences.
  WorkspaceFeature.formHelpHints,
  WorkspaceFeature.setupGuide,
  WorkspaceFeature.memberGettingStarted,
  WorkspaceFeature.placeFeedback,
  WorkspaceFeature.uiAnimations,
  WorkspaceFeature.regionalFormats,
  WorkspaceFeature.navigationStyle,
  WorkspaceFeature.memberAccountMenu,
  WorkspaceFeature.demoMode,
  WorkspaceFeature.documents,
  WorkspaceFeature.pdfExport,
  WorkspaceFeature.memberDataExport,
  WorkspaceFeature.workspaceOverview,
  WorkspaceFeature.decisionSurface,
  WorkspaceFeature.biReportDesigner,
  WorkspaceFeature.taskRecorder,
  WorkspaceFeature.recordingPrivacy,
  // The twin is made, and deployed to, where it is used; the server
  // wizard runs on the device, outside any space.
  WorkspaceFeature.environmentPairs,
  WorkspaceFeature.deployments,
  WorkspaceFeature.instanceWizard,
  // Project schedule: nothing to set up.
  WorkspaceFeature.projectSchedule,
  // Milestones: the switch, which comes with the projects; nothing to set up.
  WorkspaceFeature.projectMilestones,
  // Members' time: the switch, which comes with the projects, and one setting; no step of its own.
  WorkspaceFeature.projectTime,
  // Bring data from a file: nothing to set up.
  WorkspaceFeature.dataTakeOn,
  // Delivery charges: nothing to set up.
  WorkspaceFeature.deliveryCharges,
  // Customers' own codes: nothing to set up.
  WorkspaceFeature.customerItemCodes,
  // Orders with linked businesses: the link itself is made on the customer and on the supplier.
  WorkspaceFeature.interWorkspaceOrders,
  // Businesses on other servers: nothing to set up.
  WorkspaceFeature.businessesOnOtherServers,
  // Date and time of a test business: nothing to set up.
  WorkspaceFeature.systemDate,
};

Set<WorkspaceFeature> _levelled() => {
  for (final levels in setupLevels.values)
    for (final level in levels) ...level.features,
  // #3704 -- a feature of an addition is a configured choice too
  for (final a in setupAdditions) ...a.features,
};

Set<WorkspaceFeature> _withoutStep() => _levelled().difference({
  for (final s in setupSteps)
    if (s.feature != null) s.feature!,
  for (final taken in setupStepTakesIn.values) ...taken,
  ..._switches,
});

void main() {
  test('every step has its title and its hint in all five languages', () {
    final missing = [
      for (final locale in AppLocalizations.supportedLocales)
        for (final s in setupSteps)
          if (lookupAppLocalizations(locale) case final l10n)
            for (final (what, text) in [
              ('title', l10n.setupStepTitle(s.id)),
              ('hint', l10n.setupStepHint(s.id)),
            ])
              if (text == s.id || text.trim().isEmpty)
                '${locale.languageCode}: ${s.id} $what',
    ];
    expect(missing, isEmpty, reason: 'add the step to setup_guide_*.arb');
  });

  test('every step opens a route the router registers', () {
    final unknown = [
      for (final s in setupSteps)
        if (!routeRules.any((r) => r.matches(Uri.parse(s.route).path)))
          '${s.id} → ${s.route}',
    ];
    expect(unknown, isEmpty);
  });

  test('the level features without a step only ever get fewer', () {
    final count = _withoutStep().length;
    expect(
      count,
      lessThanOrEqualTo(_withoutStepBaseline),
      reason:
          'a feature joined a level without a step: take it in on the step '
          'that sets it up, or name it as a switch with nothing to set up '
          '(setupStepTakesIn, _switches). Without a step: '
          '${(_withoutStep().map((f) => f.name).toList()..sort()).join(', ')}',
    );
    expect(
      count,
      _withoutStepBaseline,
      reason: 'a step took a feature in: lower _withoutStepBaseline to $count',
    );
  });

  test('the ratchet counts what it says: no feature a step names is among '
      'those without', () {
    final named = {
      for (final s in setupSteps)
        if (s.feature != null) s.feature!,
    };
    expect(named, isNotEmpty);
    expect(_withoutStep().intersection(named), isEmpty);
  });

  test('the reach names real steps, and each feature has one home', () {
    final ids = {for (final s in setupSteps) s.id};
    expect(setupStepTakesIn.keys.where((id) => !ids.contains(id)), isEmpty);
    final own = {
      for (final s in setupSteps)
        if (s.feature != null) s.feature!,
    };
    final homes = <WorkspaceFeature, List<String>>{};
    for (final MapEntry(key: id, value: fs) in setupStepTakesIn.entries) {
      for (final f in fs) {
        (homes[f] ??= []).add(id);
      }
    }
    expect(
      [
        for (final MapEntry(key: f, value: ids) in homes.entries)
          if (ids.length > 1 || own.contains(f) || _switches.contains(f))
            f.name,
      ],
      isEmpty,
      reason: "a feature is a step's own, taken in by one step, or a switch",
    );
    expect(_switches.intersection(own), isEmpty);
  });

  test('the reach and the switches name only level features', () {
    final levelled = _levelled();
    expect(
      [
        for (final f in {
          for (final taken in setupStepTakesIn.values) ...taken,
          ..._switches,
        })
          if (!levelled.contains(f)) f.name,
      ],
      isEmpty,
    );
  });
}
