// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The repositories that hold ONE space's rows, answered per space.
//
// The demo has separate Pézenas, Leipzig, London and New York spaces,
// and most in-memory repositories answer their rows whatever workspace id
// is asked. Each space therefore has its own, and the provider answers
// with the one of the space being looked at — the current workspace, as
// every screen reads it. Switching spaces rebuilds these providers, and
// everything built on them, exactly as a switch does in live mode.
//
// No cycle: the current workspace is read from the LIST repository
// (`workspaceListRepositoryProvider`), which is never routed.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../app/attention_wiring.dart';
import '../../app/business_day_wiring.dart';
import '../../app/business_icon_wiring.dart';
import '../../app/country_coverage_wiring.dart';
import '../../app/demo_business_start_wiring.dart';
import '../../app/demo_configuration_wiring.dart';
import '../../app/desk_members/demo_who_sees_me.dart';
import '../../app/finance_hosts_wiring.dart';
import '../../app/me_money_wiring.dart';
import '../../app/member_roles_wiring.dart';
import '../../app/overview_today_wiring.dart';
import '../../app/private_values_wiring.dart';
import '../../app/setup_step_values_wiring.dart';
import '../../app/system_date_wiring.dart';
import '../../app/take_on_wiring.dart';
import '../storage/resume_place_store.dart';
import 'data/bank_statement_repository.dart';
import 'data/calendar_repository.dart' show FakeCalendarRepository;
import 'data/demo_booking_prices.dart';
import 'data/demo_money.dart';
import 'data/demo_sessions.dart' show demoMySessionsOverride;
import 'data/finance_kpi_repository.dart';
import 'data/kpi_repositories.dart' show DemoBankKpiRepository;
import 'data/money/demo_invoice_issue_drafts.dart';
import 'data/money/demo_invoice_original_repository.dart';
import 'data/my_reservations_repository.dart';
import 'data/series_previewer.dart';
import 'data/workspace_repository.dart' show FakeWorkspaceRepository;
import 'data/workspace_repository.dart' show FakeWorkspaceMembership;
import 'demo_app_seams.dart';
import 'demo_finance_commands.dart';
import 'demo_fixture.dart';
import 'demo_space_ids.dart';
import 'demo_space_pick.dart';
import 'demo_space_rentals.dart';
import 'routing/demo_bank_entry_facts.dart';
import 'routing/demo_routing_features.dart';
import 'routing/demo_space_money_ports.dart';
import 'routing/demo_space_routing_rules.dart';
import 'routing/demo_space_stock_kit.dart';
import 'routing/demo_space_stock_ports.dart';
import 'routing/demo_space_till_ports.dart';

/// Demo's one fictional installation: nothing is verified against a server, and every client borrows the fakes (#1625).
const kDemoInstallationId = '00000000-0000-4000-8000-00000000de30';

/// #2553 — the spaces as the own-reservations read sees them: one
/// installation, read the way a workspace host answers. A space's name is
/// looked up when a page is built, and a space the session no longer lists is named by its id rather than refused.
DemoMyReservationsRepository _myReservations(DemoFixture fixture) =>
    DemoMyReservationsRepository(
      installationId: kDemoInstallationId,
      // #3846 — read at each page: a space is built when its bookings are asked.
      spaces: _everySpace(fixture),
      workspaceName: (id) =>
          fixture.workspaces.workspaces.where((w) => w.id == id).firstOrNull?.name ?? id,
      // #2553 C2 — each space's own zone, as its workspace row holds it (the
      // rows of every space are in the one list).
      workspaceZone: (id) =>
          fixture.workspaces.workspaces.where((w) => w.id == id).firstOrNull?.timezone,
    );

Iterable<DemoReservationSource> _everySpace(DemoFixture fixture) sync* {
  for (final key in DemoSpaceKey.values) {
    // one the Demo has not opened yet holds nothing of theirs, and reading it would build it
    if (!fixture.workspaces.workspaces.any((w) => w.id == key.id)) continue;
    final space = fixture.space(key);
    yield (floorPlan: space.floorPlan, reservations: space.reservations);
  }
}

/// #3634 — the visitor's own classes, read and acted on in the reference business.
List<Override> _mySessions(DemoFixture fixture) => demoMySessionsOverride(
  fixture.money,
  // who the persona is in each business of the Demo; null where they are no active member
  (id) {
    if (id == demoFirstSpaceId) return fixture.actor.memberId;
    final key = DemoSpaceKey.values.where((k) => k.id == id).firstOrNull;
    // a business the Demo has not opened to them is not in their list, and asking it would build it
    if (key == null || !fixture.workspaces.workspaces.any((w) => w.id == id)) return null;
    final mine = fixture.space(key).workspaces.myMember;
    return mine.userId == fixture.profiles.myUserId && mine.workspaceId == id && mine.status.name == 'active'
        ? mine.id
        : null;
  },
  demoFirstSpaceId,
  nameOf: (id) => fixture.workspaces.workspaces.where((w) => w.id == id).firstOrNull?.name ?? id,
  zoneOf: (id) => fixture.workspaces.workspaces.where((w) => w.id == id).firstOrNull?.timezone,
  moneyOf: (id) => switch (DemoSpaceKey.values.where((k) => k.id == id).firstOrNull) {
    final key? => fixture.space(key).money,
    null => null,
  },
);

DemoFinanceKpiRepository _cityKpi(DemoFixture fixture, DemoMoney money, Future<void>? ready) =>
    DemoFinanceKpiRepository(money: money, workspaces: fixture.workspaces, now: fixture.seededAt, ready: ready);

/// Whether the person looking at the open space holds [permission] there.
bool _may(Ref ref, WorkspacePermission permission) => ref.read(myPermissionsProvider).contains(permission);

/// The workspaces of [space], which keep everything a business made there starts with.
FakeWorkspaceRepository _workspacesOf(Ref ref, DemoSpaceParts space) =>
    space.workspaces
      ..keepBusinessStart = demoStartKeeper(ref, keepRates: space.money.keepRatesOfCreated)
      ..keepConfiguration = demoConfigurationKeeper(ref)
      ..readerLanguage = demoReaderLanguage(ref);

/// The calendar of [space], which also answers who can see the data of the person looking, in any business of the Demo; of
/// one the Demo does not hold it knows nothing.
FakeCalendarRepository _calendarOf(Ref ref, DemoFixture fixture, DemoSpaceParts space) =>
    space.calendar
      ..whoSees = (id) {
        final key = DemoSpaceKey.values.where((k) => k.id == id).firstOrNull;
        final business = fixture.workspaces.workspaces.where((w) => w.id == id).firstOrNull;
        if (key == null || business == null) return null;
        final DemoSpaceParts(workspaces: people, :roles) = fixture.space(key);
        return demoWhoSeesMe(
          ref,
          business: business,
          me: people.myMember,
          people: people.otherMembers,
          holders: people.deciders(business, roles.grantedTo),
          given: fixture.stores.home.billingAccess.holdersOf(id, people.myMember.id),
        );
      };

/// The per-space overrides of a Demo scope over [fixture]. Each provider
/// answers with the space being looked at, and that space is built when it is
/// first read (#3846): nothing here builds the others.
List<Override> demoSpaceOverrides(DemoFixture fixture) {
  final tills = DemoTills.on(fixture);
  DemoSpaceParts open(Ref ref) => tills.spaceWithTill(fixture, demoOpenSpace(ref));
  DemoMoney money(Ref ref) => open(ref).money;
  // One of each per space, made when the space is first read in this scope.
  final actions = demoSpacesOf(
    (key) => FakeInvoiceActionCommands(fixture.space(key).money),
  );
  final payments = demoSpacesOf((key) {
    final space = fixture.space(key);
    return DemoRecordedPaymentsRepository(
      money: space.money,
      workspaces: space.workspaces,
    );
  });
  final myReservations = _myReservations(fixture);
  // the session's, not this container's: what a visitor put away and sold stands whoever they look as
  final stocks = DemoStocks.on(fixture);
  // #3865 — each space's last bank statement lives on the fixture.
  final banks = demoMapSpaces(fixture.stores, (s) => s.bank);
  // #3853 — the stored originals, one store for the Demo's invoices.
  final originals = DemoInvoiceOriginalRepository(
    storedBy: () => fixture.auth.currentUserId,
    now: () => fixture.seededAt,
  );
  return [
    invoiceOriginalRepositoryProvider.overrideWith((ref) => originals),
    workspaceRepositoryProvider.overrideWith((ref) => _workspacesOf(ref, open(ref))),
    floorPlanRepositoryProvider.overrideWith((ref) => open(ref).floorPlan),
    // #2631 — rooms, parking areas and chargers live in memory.
    planResourceRepositoryProvider.overrideWith(
      (ref) => open(ref).planResources,
    ),
    chargingStationRepositoryProvider.overrideWith(
      (ref) => open(ref).chargingStations,
    ),
    reservationRepositoryProvider.overrideWith(
      (ref) => open(ref).reservations
        // #3269 -- as on the server, a booking needs makeReservations.
        ..mayBook = (() => ref
            .read(myPermissionsProvider)
            .contains(WorkspacePermission.makeReservations))
        // #3293 -- another member's booking is an administrator's act.
        ..mayActForOthers = (() => demoAdministers(ref.read(myMemberProvider).value))
        ..isActiveMember = ((id) =>
            open(ref).workspaces.memberOf(id)?.status == MemberStatus.active),
    ),
    // #2553 — the visitor's own bookings of both spaces, one installation.
    myReservationsRepositoryProvider.overrideWithValue(myReservations),
    // #3634 — the visitor's own classes, beside their bookings, for Me.
    ..._mySessions(fixture),
    // Where the visitor was last stays in the Demo and with the person they look through: the next has been nowhere yet.
    resumePlaceStoreProvider.overrideWith((ref) => InMemoryResumePlaceStore()),
    // #2553 C3 — View, Check in and Cancel on the fixture's own spaces.
    myReservationActionsProvider.overrideWithValue(
      DemoMyReservationActions(myReservations, invoiceNumberOf: (space, id) => demoRentInvoiceOf(fixture, space, id)),
    ),
    // #2553 C2 / #3696 — read for every space the persona's personal home names.
    myReservationsSourcesFromMe, ...mySessionsFromMe, pendingAdmissionsFromMe,
    // #2557 C5 — Me › Finances reads the same hosts; the fixture's spaces
    // are the personal home's own, answered by its own read.
    ...meMoneyFromApp,
    financeHostsFromMe, financeHomeFromMe, demoFinanceCommands(fixture), demoBilledFinanceCommands(fixture),
    ...memberRolesFromFeatures, ...overviewTodayFromFeatures, // #4690 #4935
    ...attentionFromFeatures, // what needs you, from the features that own the work
    countryChoiceNoticeFromMoney, usualVatRatesFromMoney, setupStepValuesFromFeatures, ...takeOnFromApp, // lib/app
    // #4167 — My businesses names the person's production spaces.
    businessWorkspacesFromApp,
    // #4426 — the money screens offer the business's day.
    businessDayFromApp, businessIconFromApp, ...systemDateFromApp,
    // #2552 XPRIV-01 — the persona's mask choice, as the app reads it.
    privateValuesFromAccount,
    // The app's own derivations over the Demo's data: the till's policies; an audience and the active settings.
    ...demoAppSeams, audienceMembersFromReservations, audienceRolesFromWorkspace, activeSettingsFromWorkspace,
    // #2575
    seriesPreviewerProvider.overrideWith(
      (ref) => FakeSeriesPreviewer(open(ref).reservations),
    ),
    eventRepositoryProvider.overrideWith((ref) => open(ref).events),
    calendarRepositoryProvider.overrideWith((ref) => _calendarOf(ref, fixture, open(ref))),
    // #2591 / #4404 — each money port has its own demo adapter over the
    // space's one in-memory store; no provider serves the whole facade.
    // #2380 — the main space's last bank statement; the second has none yet.
    bankStatementRepositoryProvider.overrideWith((ref) {
      final bank = demoBankOf(ref, banks, tills);
      return demoBankWithEntries(ref, bank, demoOpenPurchases(ref, fixture), demoOpenBooks(ref, fixture))
        ..actingMemberId = (() => fixture.activeMemberId)
        ..mayPaySuppliers = (() => _may(ref, WorkspacePermission.recordOutgoingPayments))
        ..mayOpenBills = (() =>
            _may(ref, WorkspacePermission.viewFinances) || _may(ref, WorkspacePermission.managePurchases))
        ..mayUnmatch = (() => ref
            .read(myPermissionsProvider)
            .contains(WorkspacePermission.issueInvoices));
    }), bankAccountRepositoryProvider.overrideWith((ref) => demoBankAccountsOf(demoPickSpace<FakeBankStatementRepository>(ref, banks))), // #4496
    // #5206 — the bank figures over the open space's own statement lines.
    bankKpiRepositoryProvider.overrideWith(
      (ref) => DemoBankKpiRepository(
        bank: demoPickSpace<FakeBankStatementRepository>(ref, banks),
        now: fixture.seededAt,
      ),
    ),
    // #3060 F5 — the register a plain member reads is their own invoices, as on the server.
    invoiceQueriesProvider.overrideWith((ref) => money(ref).invoiceQueries..ownOnlyFor = () => _ownInvoicesOf(ref)),
    invoiceIssueDraftsProvider.overrideWith(_issueDrafts),
    ...demoMoneyPortOverrides(money, stocks, (ws) => demoSpaceRentals(fixture, DemoSpaceKey.of(ws)).lines(ws)),
    ...demoStockPortOverrides(stocks),
    // #2585
    invoiceActionCommandsProvider.overrideWith(
      (ref) => demoPickSpace(ref, actions),
    ),
    creditRepositoryProvider.overrideWith((ref) => open(ref).credits),
    // #3843 — what each booking of the open space is charged, by the
    // server's rules over the space's own data.
    bookingPriceReadsProvider.overrideWith((ref) {
      final space = open(ref);
      final key = demoOpenSpace(ref);
      return DemoBookingPriceReads(
        reservations: space.reservations,
        plan: space.floorPlan,
        credits: space.credits,
        passes: () => ref.read(guestPassRepositoryProvider).passesSold(key.id),
        statement: space.money.accountQueries.fetchStatement,
        currency: key.currency,
        readsAll: () => ref
            .read(myPermissionsProvider)
            .contains(WorkspacePermission.viewFinances),
        me: () => ref.read(myMemberProvider).value?.id,
      );
    }),
    accessoryRepositoryProvider.overrideWith((ref) => open(ref).accessories),
    workspaceFieldsRepositoryProvider.overrideWith((ref) => open(ref).fields),
    workspaceRolesRepositoryProvider.overrideWith((ref) => open(ref).roles),
    // #1924 — the finance cards sum the space's own invoices and matches,
    // with the server's predicates.
    financeKpiRepositoryProvider.overrideWith((ref) => _cityKpi(fixture, money(ref), demoStockSeeded(ref))),
    ...demoHmrcOverrides(fixture),
    // #2578 — the payments behind the collected figure, from the same
    // matches the finance cards sum.
    recordedPaymentsRepositoryProvider.overrideWith((ref) => demoPickSpace(ref, payments)),
    ...demoTillOverrides(tills, stocks, fixture),
    ...demoStockTraceOverrides(stocks, tills),
  ];
}

/// #3060 F5 -- whose invoices alone the reader sees: nobody's limit (null) with finances or invoicing rights, else
/// their own. #4956 -- the reader is known first: a read asked before the member and the space answered waits for them
/// instead of reading nothing; still unknown, it reads nothing rather than everything.
Future<String?> _ownInvoicesOf(Ref ref) async {
  await ref.read(myMemberProvider.future);
  await ref.read(currentWorkspaceProvider.future);
  final rights = ref.read(myPermissionsProvider);
  if (rights.contains(WorkspacePermission.viewFinances) || rights.contains(WorkspacePermission.issueInvoices)) {
    return null;
  }
  return ref.read(myMemberProvider).value?.id ?? '';
}

/// #4105 — the Demo's dry run of an issue: the essentials, the parties an issue would store where the space knows them
/// (Milan), and whether the space has a platform that sends its bills.
DemoInvoiceIssueDrafts _issueDrafts(Ref ref) => DemoInvoiceIssueDrafts(
  ref.watch(invoiceQueriesProvider),
  sends: (ws) async => (await ref.read(eInvoiceTransmissionsProvider).fetchEInvoiceStatus(ws)).configured,
);
