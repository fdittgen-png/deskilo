// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1373 / #1374 — the space a visitor lands in.
//
// One deterministic set of rooms, people and bookings, built from the
// same in-memory repositories the suite has always driven (ADR 0028).
// Deliberately small here: this is the shape, and #1374 is the full
// cross-domain dataset. What it already settles:
//
//   * **the clock is injected** ([kTestNow]), so a booking "today" never
//     expires out of the demo the way a hard-coded date would;
//   * **the identities are synthetic** — no name, address or e-mail of
//     any real person reaches this file, and none ever may;
//   * **it is a production-looking workspace**, because a visitor should
//     see what the product looks like in use, not a development strip.
import '../../features/profile/domain/left_business.dart';
import '../../features/profile/domain/profile.dart';
import '../../features/workspace/domain/bi_saved_view.dart';
import 'data/accessory_repository.dart';
import 'data/auth_repository.dart';
import 'data/book_profile_repository.dart';
import 'data/booking_right_reservations.dart';
import 'data/calendar_repository.dart';
import 'data/conversation_visibility.dart';
import 'data/credit_repository.dart';
import 'data/decision_effects.dart';
import 'data/demo_class_week.dart' show demoClassesAt;
import 'data/demo_feature_gate.dart';
import 'data/demo_money.dart';
import 'data/demo_projects.dart' show followDemoMemberTime;
import 'data/demo_sessions.dart' show demoSessionCalendar;
import 'data/demo_workspace_domain.dart';
import 'data/deployment_repository.dart';
import 'data/device_prefs.dart';
import 'data/event_repository.dart';
import 'data/event_visibility.dart';
import 'data/floor_plan_repository.dart';
import 'data/guest_participation_repository.dart';
import 'data/invoice_group_repository.dart';
import 'data/messenger_repository.dart';
import 'data/money/demo_member_statement.dart';
import 'data/notification_service.dart';
import 'data/plan_resource_repository.dart';
import 'data/profile_repository.dart';
import 'data/public_directory_repository.dart';
import 'data/realtime_sync.dart';
import 'data/stores.dart';
import 'data/workspace_fields_repository.dart';
import 'data/workspace_repository.dart';
import 'data/workspace_roles_repository.dart';
import 'demo_clock.dart';
import 'demo_dataset.dart';
import 'demo_house_space.dart';
import 'demo_lazy_spaces.dart';
import 'demo_london_space.dart';
import 'demo_new_york_space.dart';
import 'demo_outward_edges.dart';
import 'demo_persona.dart';
import 'demo_practice_space.dart';
import 'demo_second_space.dart';
import 'demo_space_listing.dart';
import 'demo_space_listings.dart';
import 'demo_space_pick.dart';
import 'demo_space_stores.dart';
import 'demo_trade_city_space.dart';
import 'demo_twin_space.dart';
import 'seed/demo_attempt_notice_seed.dart';
import 'seed/demo_billing_customer_seed.dart' show demoBillingCustomerIds;
import 'seed/demo_booking_seed.dart';
import 'seed/demo_calendar_seed.dart';
import 'seed/demo_city_people_seed.dart';
import 'seed/demo_commerce_seed.dart';
import 'seed/demo_cycle_count_seed.dart';
import 'seed/demo_decision_seed.dart';
import 'seed/demo_french_reporting_seed.dart';
import 'seed/demo_goods_abroad_seed.dart' show demoStartingViesChecks;
import 'seed/demo_history_seed.dart';
import 'seed/demo_logo.dart';
import 'seed/demo_member_numbers_seed.dart';
import 'seed/demo_member_time_seed.dart';
import 'seed/demo_money_finish.dart';
import 'seed/demo_money_seed.dart';
import 'seed/demo_network_seed.dart';
import 'seed/demo_newcomers_seed.dart';
import 'seed/demo_people_seed.dart';
import 'seed/demo_plan_booking_seed.dart' show seedDemoPhotos;
import 'seed/demo_public_offer.dart';
import 'seed/demo_reachable_seed.dart';
import 'seed/demo_resource_seed.dart';
import 'seed/demo_room_seed.dart';
import 'seed/demo_second_space_seed.dart';
import 'seed/demo_space_seed.dart';
import 'seed/demo_stock_low_seed.dart';
import 'seed/demo_trade_city_seed.dart';
import 'seed/demo_twin_seed.dart';
import 'seed/demo_two_records_seed.dart' show seedDemoTwoRecordsInvoice;
import 'seed/demo_use_case_seeds.dart';
import 'seed/demo_vat_numbers_seed.dart';
import 'seed/demo_year_seed.dart';

/// #1565 — who the visitor is acting AS, for the repositories whose
/// subject is implicit.
///
/// One mutable cell rather than a field on each fake: the booking
/// repository and the event repository both have to stamp the same
/// person, and two copies of "the active member" is exactly how they
/// came apart — a persona switch moved the displayed identity and left
/// every booking attributed to the owner.
class DemoActor {
  DemoActor(this.memberId);

  String memberId;
}

/// Everything one Demo session runs on. Built once per session and
/// thrown away when it ends: a reset is a new [DemoFixture], never a
/// cleanup of the old one.
class DemoFixture implements DemoSpaceParts {
  DemoFixture._({
    required this.actor,
    required this.prefs,
    required this.auth,
    required this.workspaces,
    required this.floorPlan,
    required this.reservations,
    required this.events,
    required this.calendar,
    required this.money,
    required this.holds,
    required this.credits,
    required this.accessories,
    required this.chargingStations,
    required this.profiles,
    required this.deployments,
    required this.directory,
    required this.guests,
    required this.messenger,
    required this.biViews,
    required this.files,
    required this.imports,
    required this.fields,
    required this.roles,
    required this.realtime,
    required this.notifications,
    required this.badge,
    required this.outward,
    required this.seededAt,
    required this._listings,
    required this._twinSource,
  });

  void _wirePublicOffer() {
    wireDemoPublicOffer(
      directory,
      (id) => workspaces.target(id) ??
          listings.where((listing) => listing.id == id).firstOrNull?.row,
      (id) => space(DemoSpaceKey.of(id)).money.commercialTerms.fetchServices(id),
      (id) {
        final rules = space(DemoSpaceKey.of(id)).workspaces;
        return {
          'open_weekdays': rules.openWeekdays[id],
          ...?rules.workHours[id]?.toRules(),
        };
      },
      () => [for (final listing in listings) ?listing.row],
    );
  }

  /// The space's feed as seeded: its events, the notices it raised and the decisions it holds. The payment notice
  /// draws its number from [money]'s series (#4859), so it is seeded after the money.
  static void _seedDemoFeed(FakeEventRepository events, DemoMoney money, DateTime today) {
    seedDemoEvents(events, today);
    seedDemoAttemptNotice(events, money, today); // #4136
    seedDemoStockLow(events, today); // #4294
    seedDemoCycleCountOverdue(events, today); // #4295
    seedDemoSessionNotices(events, today); // #3639
    seedDemoPractitionerNotices(events, today);
    seedDemoSubstituteRequest(events, today); // #5255
    seedDemoAbsenceRequest(events, today);
    seedDemoMemberTime(events, today);
    seedDemoDecisions(events, today);
    seedDemoHistoryDecisions(events, today);
  }

  /// Seeds the session. [now] is the instant the demo believes it is,
  /// so "today" is always a working day inside the opening hours.
  factory DemoFixture.build({DateTime? now}) {
    // #2327 — 10:00 in the space's own zone, on any device.
    final today = now ?? demoSeedNow;
    final workspaces = demoHomeBusiness();
    final floorPlan = FakeFloorPlanRepository();
    seedDemoPlan(floorPlan);
    seedDemoSpace(floorPlan);
    // #1565 — the ONE actor the implicit-subject repositories read. They
    // are built with a reader rather than a captured id, so a persona
    // switch moves both of them at once and neither can drift.
    final actor = DemoActor(initialDemoPersona.memberId);
    final reservations = RightsCheckedReservationRepository(actor: () => actor.memberId, clock: () => today, space: workspaces); // #4284
    final events = FakeEventRepository(
      actor: () => actor.memberId,
      clock: () => today,
      decider: () => workspaces.memberOf(actor.memberId),
    );
    // #2313 — a service charge or an expense recorded in the demo files
    // its event, as on a server.
    final money = DemoMoney(events: events, clock: () => today);
    // #2571 — legal holds; books under retention refuse a reset.
    final holds = seedDemoRetentionHolds(workspaces.workspaces.first.id, today);
    workspaces.booksKept = (id) => demoBooksKept(
      id,
      workspaces.workspaces.firstWhere((w) => w.id == id).countryCode,
      ledger: money.ledger,
      holds: holds,
      today: today,
    );
    final calendar = FakeCalendarRepository(actor: () => actor.memberId);
    final credits = FakeCreditRepository();
    seedDemoCarnets(credits);
    final fields = FakeWorkspaceFields();
    final roles = FakeWorkspaceRoles();
    seedDemoFields(fields);
    seedDemoRoles(roles);
    wireEventPeople(events, workspaces, roles, 'ws-1', () => actor.memberId);
    final accessories = FakeAccessoryRepository();
    final chargingStations = FakeChargingStationRepository(); // #2631
    // The cast first: everything below points at it (#1374).
    seedDemoPeople(workspaces);
    seedDemoReservations(reservations, floorPlan, today);
    seedDemoBookings(reservations, floorPlan, today);
    // #2313 — four years, from January three years back to the end of
    // this year: holidays first, so no booking falls on one.
    seedDemoClosures(workspaces, today);
    seedDemoHolidays(workspaces, today);
    seedDemoHistoryBookings(reservations, floorPlan, workspaces, today);
    seedDemoResources(floorPlan, chargingStations, reservations, today); // #2631
    seedDemoAnnex(floorPlan, reservations, today); // #2568
    seedDemoMoney(money, today);
    // #3305 — each member reads their own statement.
    money.accountQueries.statementSource =
        demoStatementSource(workspaces, reservations, 'ws-1',
            actor: () => actor.memberId, credits: credits, accessories: accessories);
    seedDemoHistoryMoney(money, today);
    seedDemoMoneyStory(money, today, reservations.reservations);
    seedDemoFrenchReporting(money, DateTime(today.year, today.month - 1, 28));
    seedDemoTwoRecordsInvoice(money, today);
    seedDemoNewcomers(workspaces, money, reservations, floorPlan, today); // #3674
    seedDemoYearOfResources(reservations, workspaces, today);
    finishDemoMoney(money, today);
    seedDemoUseCases(workspaces: workspaces, floorPlan: floorPlan, money: money, now: today); // #3958
    seedDemoSites(workspaces, floorPlan);
    _seedDemoFeed(events, money, today);
    seedDemoAccessories(accessories, floorPlan);
    seedDemoIdentity(workspaces);
    seedDemoBadges(workspaces, today);
    seedDemoDocuments(workspaces, today);
    seedDemoConversations(workspaces, today);
    seedDemoNegotiations(money, today);
    seedDemoVatDeclarations(money, today);
    demoClassesAt(money, demoFirstSpaceId,
        zoneName: () => workspaces.workspaces.where((w) => w.id == demoFirstSpaceId).firstOrNull?.timezone,
        closedDays: () => workspaces.closureDays.where((c) => c.workspaceId == demoFirstSpaceId).map((c) => c.day));
    seedDemoCalendar(calendar, reservations: reservations, money: money, events: events,
        sessions: () => demoSessionCalendar(money, actor.memberId)); // #3636 the persona's classes
    wireDecisionEffects(events,
        reservations: reservations, workspaces: workspaces, money: money, now: () => today);
    // #2327 — the processes that reach beyond the space: its twin, the
    // directory, guest visits, message requests, saved analyses.
    final deployments = FakeDeploymentRepository(
      actor: () => workspaces.memberNames[actor.memberId] ?? '',
      clock: () => today,
    );
    seedDemoTwin(workspaces, deployments, today,
        actorName: demoCast.first.name);
    final directory = FakeDirectoryRepository();
    seedDemoDirectory(directory);
    final (listings, twinSource) = listDemoSpaces(workspaces, floorPlan, roles, actor.memberId, today);
    // The wall tablet greets the member whose badge it read.
    reservations
      ..kioskUserId = demoCast[1].userId
      ..kioskMemberId = demoCast[1].memberId // #3293: their own booking is no conflict
      ..kioskName = demoCast[1].name;
    numberDemoMembers(workspaces, money); // #4859 the cast as seeded, each with its member number
    final problems = validateDemoFixture(workspaces: workspaces, plan: floorPlan,
        reservations: reservations, money: money, customerIds: demoBillingCustomerIds);
    if (problems.isNotEmpty) {
      // Fails closed, and says what is wrong: a session that points at a
      // member or a seat that does not exist looks fine until a screen
      // opens it (#1373's "missing context fails closed").
      throw StateError('the demo session is not coherent: '
          '${problems.join('; ')}');
    }
    return DemoFixture._(
      actor: actor,
      prefs: DemoDevicePrefs(),
      auth: FakeAuthRepository(userId: initialDemoPersona.userId)
        ..requireBadgeSignIn = demoFeatureGate(workspaces, WorkspaceFeature.badgeSignIn),
      workspaces: workspaces,
      floorPlan: floorPlan,
      reservations: reservations,
      events: events,
      calendar: calendar,
      money: money,
      credits: credits,
      accessories: accessories,
      chargingStations: chargingStations,
      profiles: _profilesForSpaces(listings, today, workspaces),
      deployments: deployments..requireDeployments = demoDeploymentsGate(workspaces),
      directory: directory,
      guests: demoGuestVisits(today),
      messenger: withDemoGroup(
        demoMessenger(
          today, actingMember: () => actor.memberId,
          actingName: () => workspaces.memberNames[actor.memberId] ?? '',
        ),
        today,
      )..liveInboxRows = (() => workspaces.inboxRowsAsSeenByMe('ws-1', demoSpaceName, workspaces.memberNames)) // #4839
        ..business = workspaces.wordsForWhatsapp
        ..requireSpaceMessages = demoFeatureGate(workspaces, WorkspaceFeature.memberNotifications),
      biViews: demoBiViews(),
      files: FakeWorkspaceFiles(),
      imports: demoConfigurationImport(money, workspaces),
      fields: fields,
      roles: roles,
      realtime: FakeRealtimeSync(),
      notifications: FakeNotificationService(),
      badge: FakeAppBadge(),
      outward: DemoOutwardEdges(),
      seededAt: today,
      holds: holds,
      listings: listings,
      twinSource: twinSource,
    ).._openHome();
  }

  /// The last step of [DemoFixture.build]: the home business is whole before anyone looks, so the first page finds what
  /// every later one finds; and a decision on a member's time reaches the project it was recorded on.
  void _openHome() {
    _wirePublicOffer();
    followDemoMemberTime(this);
    space(DemoSpaceKey.home);
  }

  /// #1565 — the member every implicit-subject write is attributed to.
  final DemoActor actor;

  /// #1564 — the per-device preferences this session owns, so nothing a
  /// visitor changes reaches the real app's.
  final DemoDevicePrefs prefs;

  final FakeAuthRepository auth;
  @override
  final FakeWorkspaceRepository workspaces;
  @override
  final FakeFloorPlanRepository floorPlan;
  @override
  final RightsCheckedReservationRepository reservations;
  @override
  final FakeEventRepository events;
  @override
  final FakeCalendarRepository calendar;
  @override
  final DemoMoney money;

  /// #2571 — the space's legal holds.
  final FakeRetentionHoldRepository holds;
  @override
  final FakeCreditRepository credits;
  @override
  final FakeAccessoryRepository accessories;

  /// #2631 — the chargers of the demo's EV parking slots.
  @override
  final FakeChargingStationRepository chargingStations;
  final FakeProfileRepository profiles;
  final FakeDeploymentRepository deployments;

  /// #2327 — the public directory, the guest's visits, this server's
  /// messenger and the saved analyses, seeded so a Reset reseeds them.
  final FakeDirectoryRepository directory;
  final FakeGuestParticipationRepository guests;
  final FakeMessengerRepository messenger;

  /// #3556 — the persona's own groups of invoices, none until it files one.
  final FakeInvoiceGroupRepository invoiceGroups = FakeInvoiceGroupRepository();
  final InMemoryBiViewRepository biViews;
  final FakeWorkspaceFiles files;
  final InMemoryWorkspaceImport imports;

  /// #1288 — the workspace's own questions, and the answers.
  @override
  final FakeWorkspaceFields fields;

  /// #1528 — the roles this space defined itself.
  @override
  final FakeWorkspaceRoles roles;
  final FakeRealtimeSync realtime;
  final FakeNotificationService notifications;
  final FakeAppBadge badge;

  /// #1377 — what a demo session TRIED to send outwards, and never did.
  final DemoOutwardEdges outward;

  /// The instant this session believes it is.
  final DateTime seededAt;

  /// The last check of the VAT number of each member and customer.
  late final viesChecks = demoStartingViesChecks(seededAt);

  final DemoListings _listings;
  final DemoTwinSource _twinSource;
  late final DemoLazySpaces _spaces = DemoLazySpaces(this, _listings, _twinSource);

  /// #3846 — the spaces beside this one are built when first read, each on
  /// its own, seeded as at the start (see [DemoLazySpaces]).
  ///
  /// The second space (Leipzig), with repositories of its own.
  DemoSecondSpaceData get secondSpace => space(DemoSpaceKey.leipzig) as DemoSecondSpaceData;
  DemoLondonData get london => space(DemoSpaceKey.london) as DemoLondonData;
  DemoNewYorkData get newYork => space(DemoSpaceKey.newYork) as DemoNewYorkData;

  /// #3832 — the trade cities: Zurich (francs) and Milan (euros).
  DemoTradeCityData get zurich => space(DemoSpaceKey.zurich) as DemoTradeCityData;
  DemoTradeCityData get milan => space(DemoSpaceKey.milan) as DemoTradeCityData;

  /// #3863 — the practice in Berlin, the one business without places.
  DemoPracticeData get practice => space(DemoSpaceKey.practice) as DemoPracticeData;

  /// #4008 — the houses whose owners welcome the members of the
  /// organisation's other houses at once.
  final Set<String> houseWelcomes = {};

  /// #4008 — the listing of every space beside the main one.
  List<DemoSpaceListing> get listings => _spaces.everyListing;

  /// #4005 — the house abroad the Demo adds (dormant until [revealHouse]).
  DemoHouseData get house => space(DemoSpaceKey.house) as DemoHouseData;

  /// #4005 — the house appears: its row, and the persona as its owner.
  void revealHouse() => _spaces.listings.house.reveal(actor.memberId);

  /// #3631 — Studio Brighton appears, for the persona: the Demo link that names it opens it.
  void revealStudio() => _spaces.listings.studio.reveal(actor.memberId);

  /// Emil's own business appears, for the persona: the Demo link that names it opens it.
  void revealPilates() => _spaces.listings.pilates.reveal(actor.memberId);

  /// Whether the house has been added in this session.
  bool get houseRevealed => !_spaces.listings.house.dormant;

  /// #3302 — the main space's development twin, with stores of its own.
  DemoTwinData get twin => space(DemoSpaceKey.twin) as DemoTwinData;

  /// #3865 — what each space keeps for the whole session (purchases,
  /// suppliers, bank, books, lease, register, rooms, guest passes, cost
  /// rules): built when first read, once per space.
  DemoSpaces<DemoSpaceStores> get stores => _spaces.stores;

  /// The space [key] names, built now if it was not yet.
  DemoSpaceParts space(DemoSpaceKey key) => _spaces.space(key);

  /// The spaces built so far: the main space, and each other from its first read.
  Set<DemoSpaceKey> get builtSpaces => _spaces.builtSpaces;

  /// Every space's coherence problems (builds the spaces not yet built).
  List<String> validateAllSpaces() => _spaces.validateAllSpaces();

  /// Runs [build], which seeds the space [key] (or its stores), as the session
  /// started (see [DemoLazySpaces.seeded]).
  T seeded<T>(DemoSpaceKey key, T Function() build) => _spaces.seeded(key, build);

  late final FakePlanResourceRepository _homeResources = FakePlanResourceRepository(floorPlan);

  @override
  FakePlanResourceRepository get planResources => _homeResources;

  /// Who the session is currently acting as (#1565); while a space is being
  /// seeded, the persona the session started as.
  String get activeMemberId => _spaces.activeMemberId;

  /// Looks at the same space through [persona] (#1376).
  ///
  /// The DATA is untouched: only who the fixture answers `fetchMyMember`
  /// with, and the signed-in user beside it, change. Everything above
  /// reads permissions the way it does in live mode, so a member sees a
  /// member's product because `effectivePermissions` says so and not
  /// because a Demo branch hid anything.
  ///
  /// #1565 made both halves of that promise true. The viewpoint MOVES
  /// over the cast the session has — it no longer reseeds it, which used
  /// to throw away an edited subscription, a changed status and any
  /// member created during the session — and the actor moves with it, so
  /// a booking made as Bruno belongs to Bruno rather than to the owner
  /// whose id the repositories had captured at build time.
  void becomePersona(DemoPersona persona) {
    viewDemoPeopleAs(workspaces, persona.person);
    _spaces.persona = persona;
    actor.memberId = persona.memberId;
    // #3293 — a self-assignment is refused for whoever the persona is.
    roles.callerMemberId = persona.memberId;
    // A space not built yet takes the caller when it is (demo_fixture `_space`).
    for (final key in _spaces.built) {
      if (key != DemoSpaceKey.home) space(key).roles.callerMemberId = persona.memberId;
    }
    for (final listing in _spaces.everyListing) {
      listing.viewAs(persona.memberId);
    }
    // The profile rows stay; the "mine" pointer moves with the persona,
    // so Settings shows that person's own name and contact block
    // instead of the first member's (#1514).
    profiles.myUserId = persona.userId;
    calendar.onErased = (id) => profiles.leftBusinesses.removeWhere((business) => business.id == id);
    auth.signInAs(persona.userId);
  }
}

/// The profiles of everybody in the Demo. Whoever erases their data in one of [mine] keeps the profile for the others.
FakeProfileRepository _profilesForSpaces(DemoListings spaces, DateTime today, FakeWorkspaceRepository mine) =>
    seedDemoPhotos(seedDemoVatNumbers(demoProfiles(today: today)))
    ..profiles.addAll([
      for (final p in demoSecondCast)
        if (p.userId.startsWith('user-de-'))
          Profile(id: p.userId, displayName: p.name, countryCode: 'DE'),
      ...demoCityProfiles(spaces.london.workspaces, 'uk'),
      ...demoCityProfiles(spaces.newYork.workspaces, 'ny'),
      for (final (city, listing) in [(demoZurich, spaces.zurich), (demoMilan, spaces.milan)])
        ...demoCityProfiles(listing.workspaces, city.prefix),
      ...demoCityProfiles(spaces.practice.workspaces, 'practice'),
    ])
    // a business the person was a member of once: the page of their own data still names it
    ..leftBusinesses.add(const LeftBusiness(id: 'ws-left', name: 'Atelier Nord'))
    ..neededElsewhere = (left) => [
      for (final other in mine.workspaces)
        if (other.id != left) other.name,
    ];
