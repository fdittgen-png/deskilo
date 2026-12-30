// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Features screen: a switch per manifest feature; a toggle writes only
// its key and, switching on, its parent chain (#963).
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_process.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/features.dart';

void main() {
  testWidgets('features screen lists a switch per manifest feature',
      (tester) async {
    await pumpFeatures(tester);

    // #4875 -- the features the processes count: no internal capability,
    // and none another country asks for (the fixture's business is German:
    // the British MTD filing and the French till journal are left out).
    expect(
      find.byType(SwitchListTile),
      findsNWidgets(
        featureManifest.length - notSelectableIn('DE', const {}).length,
      ),
    );
    expect(notSelectableIn('DE', const {}).keys, {
      WorkspaceFeature.personalShell,
      WorkspaceFeature.availabilitySearch,
      WorkspaceFeature.guestParticipation,
      WorkspaceFeature.mtdSubmission,
      WorkspaceFeature.counterIscaFr,
    });
    // Everything defaults ON — except adminSeatBlocking (#161),
    // accessorySupplements (#170), onlinePayments (0043), the
    // level-booking pair (0050) and the invoice delegation (0060),
    // which the owner must explicitly activate.
    expect(switchTitled(tester, 'Admins can block seats').value, isFalse);
    expect(switchTitled(tester, 'Accessory supplements').value, isFalse);
    expect(switchTitled(tester, 'Online payments').value, isFalse);
    expect(switchTitled(tester, 'Desk, office & level reservations').value, isFalse);
    expect(
      switchTitled(tester, 'Admins can assign levels').value,
      isFalse,
    );
    expect(switchTitled(tester, 'Admins issue invoices').value, isFalse);
    final onCount = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .where((t) => t.value)
        .length;
    // Default-off owner decisions: adminSeatBlocking, accessorySupplements,
    // onlinePayments, levelBooking, adminLevelAssign, adminInvoicing,
    // autoCheckInOut (#396), badgeSignIn (#662) and, since #914,
    // managedProfileAccess — narrowing who administers a profile is
    // opt-in, because the rule nobody narrowed is what #887 already did.
    // #985 — vatRateHistory and vatCounterparty are opt-in too.
    // #1274 — publicHolidays is the twenty-first: generating a year of
    // closure days changes what a subscription includes.
    // #1279 — carnets is the twenty-second: selling prepaid half-days.
    // #1289 — workspaceBranding is the twenty-third: colours are chosen.
    // #1287 — customRoles is the twenty-fourth: a bureau asks for it.
    // #1247 — decisionSurface is the twenty-seventh: it sits beside the
    // alerts face rather than replacing it, and which of the two ranks
    // the requests is a question an owner answers, not one the default
    // answers for them.
    // #1514 — recordingPrivacy is the twenty-eighth: filming mode is
    // switched on for the length of a shoot and off after, so a space
    // that started with it on would show its members names none of them
    // recognise.
    // #1598 — memberAccountMenu is the twenty-ninth: renaming the entry
    // a member meets is a decision a space makes, not one a default
    // makes for it.
    // #1607 — mcpAccess is the thirtieth: a workspace is never reachable
    // by a machine it did not ask to be reachable by, and asking is only
    // the first of the steps that lead to one being allowed in.
    // #2051 — holidayImport is the thirty-second: it writes closure days.
    // #1918 — capacityKpi is the thirty-third: a management figure.
    // #1869 — accountingBook is the thirty-fourth: a finance decision.
    // #1865 — taskRecorder is the thirty-fifth: recording is offered
    // deliberately.
    // #2579 — biReportDesigner: authoring reports is asked for.
    // #2582 — purchaseAnalytics: the purchase figures are asked for.
    // #2583 — workspaceOverview: the overview is asked for.
    // #2552 — personalShell: the person's layer is the installation's decision.
    // #3031 — foreignCurrencyPurchases: another currency is asked for.
    // #2370 — accountingConnectors: the accounting systems are asked for.
    // #2380 — bankImport: reading the bank's statements is asked for.
    // #2470 — mtdSubmission: filing with the tax authority is asked for.
    // #3307 — purchaseOrders: ordering from suppliers is asked for.
    // #3308 — guestPasses: selling passes at the desk is asked for.
    // #3673 — reminderEmail and invoiceEmail: both are asked for.
    // #3824 — stockManagement: keeping a goods ledger is asked for.
    // #3997 — siteDocuments, reserved and off, is retired: one fewer.
    // #4165 — standaloneInvoicing: a standalone customer invoice is asked for.
    // #4164 — billingCustomers: invoicing customers without an account is
    // asked for.
    // #4166 — customerQuotes: quoting a billing customer is asked for.
    // #4169 — stockLots: lots and expiry are asked for.
    // #4171 — stockReceiving: receiving into stock is asked for.
    // #4178 — serviceFulfilment: following an ordered service is asked for.
    // #4170 — stockTakeOut: taking goods out is asked for.
    // #4294 — stockReorder: reorder points are asked for.
    // #4172 — stockReturns: returns and corrections are asked for; stockCounts: counts; stockCycleCounts: cycle counts.
    // #4431 — stockExpiryReport: the expiry report is asked for; #4435 — stockHandlingUnits: handling units are asked for.
    // #4362 — stockTags: RFID tags are asked for; #4359 — stockScanning: scanning is asked for.
    // #4373 — counterOfflineCash: selling offline is asked for.
    // #4364 — stockTagReads: reading many tags at once is asked for.
    // #4448 — counterTillLayout: till layouts are asked for.
    // #4368 — counterReceiptPrinter: the receipt printer is asked for.
    // #4466 — counterEmbeddedTerminal: till boards are asked for.
    // #4514 — counterCashReasons: editing the cash reasons is asked for.
    // #4523 — stockLabels: printing labels is asked for.
    // #4520 — counterStockOnKeys: the stock on the till keys is asked for.
    // #4530 — tillCategories: editing the till categories is asked for.
    // #4537 — stockCountReasons: a count's coded reason is asked for.
    // #4532 — accountingExportProfiles: keeping the export numbers per issuer is asked for.
    // #4533 — vatFilingProfiles: keeping who files the VAT returns is asked for.
    // #4558 — invoiceCreditNotes: crediting an issued invoice without a month is asked for.
    // #3630 — sessions: classes and appointments are proposed by the studio kinds, asked for elsewhere.
    // #4372 — counterTagSales: the till's NFC reader and batch tags are asked for.
    // #4561 — goodsDelivery: goods leaving on a delivery of their own is asked for.
    // #4369 — counterTseDe: a German till's TSE is asked for.
    // #4371 — counterIscaFr: a French till's journal is asked for.
    // #3633 — sessionPasses: what pays for a session is asked for.
    // #4620 — mainActivitiesOrder: which main activity comes first is asked for.
    // #4681 — promotions: a promotional price is asked for.
    // #4690 — spaceRental: renting a space out is asked for.
    // #4623 — salesOrders: the sales orders are asked for.
    // #4718 — useCatalogue: one catalogue of uses is asked for.
    // #4731 — performanceTraces: form timings are asked for.
    // #4735 — meCalendar was asked for until the owner made it on by default (9 Dec).
    // #2833 — availabilitySearch: the installation's search is asked for.
    // #3639 — sessionNotices: what a person who booked a session is told is asked for.
    // #3637 — sessionAppointments: the appointments in a practitioner's free time are asked for.
    // #4182 — clientRecords: keeping client records is asked for.
    // oneTimeCustomers: an order for a customer met once is asked for.
    // sessionRequests: a class joined on request is asked for.
    // sessionRoomReservations: a room reserved by a practitioner is asked for.
    // sessionRoomHire: a price for a room reserved for own work is asked for.
    // sessionFreelanceFees: asked for.
    // memberAbsences: asked for.
    // employees: asked for.
    // projectMilestones: asked for.
    // projectSchedule: asked for.
    // deliveryCharges: asked for.
    // customerItemCodes: asked for.
    // interWorkspaceOrders: asked for, at both businesses.
    // projectTime: asked for.
    // stockRecipes: asked for.
    // businessesOnOtherServers: asked for.
    // systemDate: asked for.
    expect(onCount, featureManifest.length - 121);
  });

  testWidgets(
      '#963 — toggling a feature writes THAT key only; the row keeps the '
      'rest, and the switch flips', (tester) async {
    final workspace = await pumpFeatures(tester);
    final before = Map.of(workspace.workspaces.single.featureFlags);

    await tester.tap(find.text('Statement and balance'));
    await acceptOptInIfAsked(tester);
    await tester.pumpAndSettle();

    expect(workspace.flagWrites.last, {'moneyTab': false},
        reason: 'a full map from a stale copy of the row undid the '
            'pilot\'s earlier switches');
    final flags = workspace.workspaces.single.featureFlags;
    expect(flags['moneyTab'], isFalse);
    for (final entry in before.entries) {
      if (entry.key != 'moneyTab') expect(flags[entry.key], entry.value);
    }
    expect(switchTitled(tester, 'Statement and balance').value, isFalse);

    // Toggling back re-enables it.
    await tester.tap(find.text('Statement and balance'));
    await acceptOptInIfAsked(tester);
    await tester.pumpAndSettle();
    expect(workspace.flagWrites.last, {'moneyTab': true});
    expect(switchTitled(tester, 'Statement and balance').value, isTrue);
  });

  testWidgets('stored overrides seed the switches', (tester) async {
    await pumpFeatures(
      tester,
      featureFlags: const {'seriesBooking': false},
    );

    expect(switchTitled(tester, 'Series booking').value, isFalse);
    expect(switchTitled(tester, 'Calendar tab').value, isTrue);
  });

  testWidgets('settings hides the Services tile when services is disabled',
      (tester) async {
    // The personal tiles above the admin section keep growing (#223/#231
    // WhatsApp + Status) — keep every asserted tile mounted.
    tester.view.physicalSize = const Size(800, 4600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpSettings(tester, featureFlags: const {'services': false});

    expect(find.text('Services'), findsNothing);
    // The owner tiles around it stay.
    expect(find.text('Pricing & packages'), findsOneWidget);
    expect(find.text('Features'), findsOneWidget);
  });

  testWidgets('settings shows the Services tile when services is enabled',
      (tester) async {
    // The personal tiles above the admin section keep growing (#223/#231
    // WhatsApp + Status, 0038 Photo) — a taller view keeps Services mounted.
    tester.view.physicalSize = const Size(800, 4600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpSettings(tester);

    expect(find.text('Services'), findsOneWidget);
  });

  testWidgets(
      'HIERARCHY: a child switch stays LIVE while its parent is off, and '
      'says what turning it on would bring with it', (tester) async {
    // #800 — this used to be greyed out. A switch an owner cannot move
    // is a dead end: they wanted the feature, and the app answered by
    // disabling the control and explaining nothing about what to do.
    await pumpFeatures(tester, featureFlags: const {'kioskMode': false});

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('feature-nfcBadges')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    final child = tester.widget<SwitchListTile>(
      find.byKey(const ValueKey('feature-nfcBadges')),
    );
    expect(child.onChanged, isNotNull);
    expect(find.textContaining('Requires'), findsWidgets);
    expect(find.textContaining('also enables'), findsWidgets);
  });

  testWidgets(
      'HIERARCHY: switching a child on switches its whole chain on',
      (tester) async {
    // badgeSignIn needs nfcBadges, which needs kioskMode. Turning the
    // deepest one on must bring both — otherwise the owner reads three
    // switches and gets no feature.
    final workspace = await pumpFeatures(
      tester,
      featureFlags: const {'kioskMode': false, 'nfcBadges': false},
    );

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('feature-badgeSignIn')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const ValueKey('feature-badgeSignIn')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    // It SAYS so before it changes two other settings, and nothing is
    // written until the owner agrees.
    final question = find.byKey(const ValueKey('feature-switch-on-dialog'));
    expect(find.descendant(of: question, matching: find.textContaining('This switches on 3 functions.')), findsOneWidget);
    expect(workspace.flagWrites, isEmpty);
    await tester.tap(find.byKey(const ValueKey('feature-switch-on-confirm')));
    await tester.pumpAndSettle();

    final written = workspace.workspaces.single.featureFlags;
    expect(written['badgeSignIn'], isTrue);
    expect(written['nfcBadges'], isTrue, reason: 'the chain comes with it');
    expect(written['kioskMode'], isTrue);
  });

  // #1190 — the screen lists 102 switches at roughly 230 px each: about
  // eight per screen, so thirteen screens of scrolling. An owner
  // looking for "the VAT one" scrolled and hoped.
  group('#1190 — finding one switch among a hundred', () {
    // The rows themselves are feature_switch_rows_test's table; these
    // prove the screen hands it the field and each row's words.
    testWidgets('typing narrows the list by name, by what a feature DOES and '
        'by what it requires; a heading over nothing is not shown',
        (tester) async {
      await pumpFeatures(tester);
      expect(find.byKey(const ValueKey('feature-badgeSignIn')),
          findsOneWidget);

      await tester.enterText(
          find.byKey(const ValueKey('features-search')), 'sign in with');
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('feature-badgeSignIn')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('feature-calendarTab')), findsNothing,
          reason: 'everything that does not match is gone, not merely '
              'scrolled past');
      expect(find.byKey(const ValueKey('feature-tier-core')), findsNothing,
          reason: 'no core feature matched, so the Core heading has '
              'nothing under it');

      await tester.enterText(
          find.byKey(const ValueKey('features-search')), 'closed days');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('feature-calendarTab')),
          findsOneWidget,
          reason: 'the word is in the DESCRIPTION, not the name');

      await tester.enterText(
          find.byKey(const ValueKey('features-search')), 'requires rfid');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('feature-badgeSignIn')),
          findsOneWidget,
          reason: 'the words are on its Requires line only');
      expect(find.byKey(const ValueKey('feature-calendarTab')), findsNothing);
    });

    testWidgets('nothing matching says so instead of showing an empty page, '
        'and clearing the field brings the whole list back', (tester) async {
      await pumpFeatures(tester);
      await tester.enterText(
          find.byKey(const ValueKey('features-search')), 'zzzznope');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('features-no-match')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('features-search-clear')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('features-no-match')), findsNothing);
      expect(find.byKey(const ValueKey('feature-calendarTab')),
          findsOneWidget);
    });

    testWidgets('"Changed" answers the other question an owner asks: '
        'what has this space actually moved', (tester) async {
      // badgeSignIn is off by default; switching it on is the one
      // deliberate choice in this workspace.
      await pumpFeatures(tester, featureFlags: const {'badgeSignIn': true});

      await tester.tap(find.byKey(const ValueKey('features-filter-changed')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('feature-badgeSignIn')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('feature-calendarTab')), findsNothing,
          reason: 'a switch at its default looks exactly like one that '
              'was deliberately set there, which is why this chip earns '
              'its place');
    });
  });
}
