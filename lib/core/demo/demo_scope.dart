// SPDX-License-Identifier: AGPL-3.0-or-later
//
//
//
//
//
// #1373 — what makes a `ProviderScope` the Demo environment.
// #1564 finished the list. "The repositories" was not the whole of what
// ADR 0028: Demo is the repository seam, with no backend behind it. This
// Everything a member could change in Demo lives in the fixture, so
// The guarantee is structural, not a promise: inside a scope built from
// a Demo scope has to own: the per-device preferences, the backend
// a cleanup of the old one (#1375).
// a payment, an e-invoice or a push cannot leave. There is no `if (demo)`
// branch to forget, because there is no code path at all.
// endpoint, the schema probe and the push pair are none of them
// implementation inside the scope. A separate root container replaces
// is that seam as a list — every provider that would otherwise resolve
// leaving the scope disposes it and a reset is a new fixture rather than
// only thing that made them isolated was that nobody had noticed.
// providers, not SharedPreferences and not `Supabase.instance`, so the
// repositories, and every one of them resolved to its real
// the fixture seeded.
// these overrides there is no Supabase client to reach, so an invitation,
// to a Supabase-backed implementation, overridden with the in-memory one
import 'package:deskilo/core/backend/connected_installation_providers.dart';
import 'package:deskilo/core/backend/operation_context.dart';
import 'package:deskilo/core/demo/data/business_kind_repository.dart';
import 'package:deskilo/core/demo/data/connected_installations.dart';
import 'package:deskilo/core/demo/data/demo_availability.dart';
import 'package:deskilo/core/demo/data/demo_bi_export_repository.dart';
import 'package:deskilo/core/demo/data/demo_kiosk_devices.dart';
import 'package:deskilo/core/demo/data/demo_my_business_kinds.dart';
import 'package:deskilo/core/demo/data/demo_sample_data_repository.dart';
import 'package:deskilo/core/demo/data/me_repository.dart';
import 'package:deskilo/core/demo/data/messenger_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_customer_statement.dart';
import 'package:deskilo/core/demo/data/money/demo_invoice_mail.dart';
import 'package:deskilo/core/demo/data/money/demo_outbox.dart';
import 'package:deskilo/core/demo/data/money/demo_period_check.dart';
import 'package:deskilo/core/demo/data/money/demo_reminder_mail.dart';
import 'package:deskilo/core/demo/data/offline_identity_connector.dart';
import 'package:deskilo/core/demo/data/personal_message_directory_repository.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/demo/data/sales_tax_repository.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/demo/data/tax_reference_repository.dart';
import 'package:deskilo/core/demo/data/workspace_application_repository.dart';
import 'package:deskilo/core/demo/demo_assistant_overrides.dart';
import 'package:deskilo/core/demo/demo_businesses_summary.dart';
import 'package:deskilo/core/demo/demo_finances.dart';
import 'package:deskilo/core/demo/demo_payment_approval.dart';
import 'package:deskilo/core/demo/demo_project_records.dart';
import 'package:deskilo/core/demo/demo_setting_seed.dart';
import 'package:deskilo/core/demo/demo_workspace_context.dart';
import 'package:deskilo/core/demo/demo_workspace_exports.dart';
import 'package:deskilo/core/demo/routing/demo_space_till_ports.dart' show demoTillSettingSeed;
import 'package:deskilo/core/instance/settings_bundle_asset.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/features/directory/providers/directory_location_providers.dart';
import 'package:deskilo/features/directory/providers/directory_providers.dart';
import 'package:deskilo/features/directory/providers/discovery_view_providers.dart';
import 'package:deskilo/features/directory/providers/messenger_providers.dart';
import 'package:deskilo/features/directory/providers/saved_places_providers.dart';
import 'package:deskilo/features/money/providers/account_activity_providers.dart';
import 'package:deskilo/features/money/providers/invoice_group_providers.dart';
import 'package:deskilo/features/money/providers/invoice_mail_providers.dart';
import 'package:deskilo/features/money/providers/payment_approval_providers.dart';
import 'package:deskilo/features/money/providers/reminder_mail_providers.dart';
import 'package:deskilo/features/money/providers/sales_tax_providers.dart';
import 'package:deskilo/features/money/providers/tax_reference_providers.dart';
import 'package:deskilo/features/money/providers/usage_read_providers.dart';
import 'package:deskilo/features/money/providers/vies_providers.dart';
import 'package:deskilo/features/visits/providers/visits_providers.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/my_business_kind_providers.dart';
import 'package:deskilo/features/workspace/providers/organisation_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_application_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../app/demo_business_move.dart' show demoMoveOverrides;
import '../../app/demo_configuration_wiring.dart' show demoReaderLanguage;
import '../../app/demo_old_records.dart' show demoOldRecordsOverrides;
import '../../app/demo_workspace_clock_wiring.dart' show demoWorkspaceClockOverrides;
import '../../app/feature_sheets_wiring.dart';
import '../../app/me_dates_wiring.dart';
import '../../app/projects_door_wiring.dart';
import '../../app/realtime_invalidations.dart';
import '../../app/recorder_target_wiring.dart';
import '../../app/shell/desk_navigation.dart';
import '../../app/shell/main_activity_device.dart';
import '../../app/shell/shell_bar_visibility.dart';
import '../../app/time_drafts_wiring.dart';
import '../../features/auth/providers/auth_providers.dart';
import '../../features/auth/providers/oauth_consent_providers.dart';
import '../../features/mcp/providers/mcp_providers.dart';
import '../../features/plan/providers/default_level_controller.dart';
import '../../features/profile/providers/personal_preferences_providers.dart';
import '../../features/reservations/domain/booking_intent.dart';
import '../../features/reservations/providers/default_period_controller.dart';
import '../../features/reservations/providers/place_feedback_providers.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/workspace/application/creation_intent.dart';
import '../../features/workspace/application/template_compare.dart';
import '../../features/workspace/domain/workspace_host.dart';
import '../../features/workspace/providers/bi_providers.dart';
import '../../features/workspace/providers/deployment_providers.dart';
import '../../features/workspace/providers/instance_providers.dart';
import '../../features/workspace/providers/kpi_providers.dart';
import '../../features/workspace/providers/local_setup_providers.dart';
import '../../features/workspace/providers/sample_data_providers.dart';
import '../../features/workspace/providers/task_context_wiring.dart';
import '../../features/workspace/providers/template_search_providers.dart';
import '../../features/workspace/providers/workbook_export_providers.dart' show biExportRepositoryProvider;
import '../../features/workspace/providers/workspace_files_providers.dart';
import '../../features/workspace/providers/workspace_host_providers.dart';
import '../../features/workspace/providers/workspace_import_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../backend/backend_settings.dart';
import '../badge/app_badge.dart';
import '../cache/cache_store.dart';
import '../devices/board_ready_waits.dart';
import '../devices/pairing_waits.dart';
import '../devices/usb_recovery_waits.dart';
import '../files/file_saver.dart';
import '../links/link_launcher.dart';
import '../locale/locale_controller.dart';
import '../navigation/event_sources.dart';
import '../navigation/navigation_style.dart';
import '../notifications/notification_providers.dart';
import '../push/push_address_store.dart';
import '../push/push_opt_out.dart';
import '../push/push_providers.dart';
import '../realtime/realtime_providers.dart';
import '../scan/front_camera.dart';
import '../scan/scan_prefs.dart';
import '../share/file_sharer.dart';
import '../share/text_sharer.dart';
import '../storage/active_workspace_store.dart';
import '../storage/booking_intent_store.dart';
import '../storage/entry_intent_store.dart';
import '../storage/help_hint_store.dart';
import '../storage/note_seen_store.dart';
import '../storage/notification_filter_store.dart';
import '../storage/pane_width_store.dart';
import '../storage/space_prefs_store.dart';
import '../theme/theme_controller.dart';
import '../time/clock.dart';
import '../webmcp/webmcp_device_switch.dart';
import 'data/demo_feature_gate.dart';
import 'data/demo_me_calendar.dart';
import 'data/demo_me_calendar_feed.dart';
import 'data/demo_me_functions.dart';
import 'data/demo_me_meetings.dart';
import 'data/demo_no_backend.dart';
import 'data/demo_project_kpi.dart' show demoProjectFigureOps;
import 'data/demo_project_schedule.dart';
import 'data/demo_projects.dart';
import 'data/demo_setup_repository.dart';
import 'data/demo_till_journal.dart' show demoTillJournalOverrides;
import 'data/demo_time_drafts.dart';
import 'data/demo_workspace_domain.dart';
import 'data/device_prefs.dart' show DemoDevicePrefs;
import 'data/fake_organisation_repository.dart';
import 'data/fake_workspace_templates.dart' show ReadyMadeInDemo, demoTemplateSearch, demoTemplateSharing;
import 'data/instance_repository.dart';
import 'data/mcp_admin_repository.dart';
import 'data/me/demo_me_account.dart';
import 'data/oauth_consent_repository.dart';
import 'data/personal_preferences_repository.dart';
import 'data/place_feedback_repository.dart';
import 'data/usage_preparation.dart';
import 'data/workbook_origin_repository.dart';
import 'demo_city_commerce_overrides.dart';
import 'demo_fixture.dart';
import 'demo_guest_pass_overrides.dart';
import 'demo_house_join.dart';
import 'demo_house_reveal.dart';
import 'demo_organisation_overview.dart';
import 'demo_receipt_printer_overrides.dart';
import 'demo_space_goods_abroad.dart' show demoViesRepository;
import 'demo_space_ids.dart' show demoFirstSpaceId;
import 'demo_space_pick.dart';
import 'demo_space_routing.dart';
import 'demo_till_layout_overrides.dart';
import 'routing/demo_routing_features.dart'
    show
        InMemoryPrivacyRecords,
        captureReaderNameFromProfile,
        linkedMeRepositoryProvider,
        meCalendarFeedRepositoryProvider,
        meCalendarRepositoryProvider,
        meFunctionsRepositoryProvider,
        meMeetingRepositoryProvider,
        meRepositoryProvider,
        memberProfileRepositoryProvider,
        privacyRecordRepositoryProvider,
        profileRepositoryProvider,
        workspaceAccessRepositoryProvider,
        workspaceExportRepositoryProvider;
import 'routing/demo_viewer.dart';
import 'seed/demo_house_seed.dart' show demoHouseCountry, demoHouseCurrency;
import 'seed/demo_organisation_seed.dart';
import 'seed/demo_reachable_seed.dart';

/// The setup guide over each space's own fixture: Pézenas holds what
/// every step names, Leipzig what a space a few weeks old holds. A space's
/// sources are made when its guide is read (#3846).
DemoSetupRepository _setupGuide(DemoFixture fixture, Ref ref) => DemoSetupRepository(
  rows: fixture.workspaces,
  settings: ref.watch(settingsRepositoryProvider),
  workOf: (id) async {
    final key = DemoSpaceKey.values.where((k) => k.id == id).firstOrNull;
    final time = demoProjectTime(fixture, id, fixture.seededAt.toIso8601String().substring(0, 10));
    return (
      quoteSent: key != null && await fixture.stores.at(key).customerQuotes.hasSent(id),
      project: time.project,
      open: time.open,
      timed: time.timed,
    );
  },
  sourcesOf: (id) {
    final key = DemoSpaceKey.values.where((k) => k.id == id).firstOrNull;
    if (key == null) return null;
    final space = fixture.space(key);
    return DemoSetupSources(
      space: space.workspaces,
      plan: space.floorPlan,
      reservations: space.reservations,
      money: space.money,
      events: space.events,
      books: switch (key) {
        DemoSpaceKey.home || DemoSpaceKey.practice => _setupBooks(fixture, key),
        _ => null,
      },
      decided: switch (key) {
        DemoSpaceKey.home => demoMainSpaceDecidedEvidence,
        DemoSpaceKey.practice => demoPracticeDecidedEvidence,
        _ => const {},
      },
    );
  },
  acknowledged: {
    DemoSpaceKey.home.id: demoMainSpaceMarkedDone,
    DemoSpaceKey.practice.id: demoPracticeMarkedDone,
  },
)..readerLanguage = demoReaderLanguage(ref);

/// #4009 -- sales tax is stated by the New York house, from its own invoices;
/// every other business states nothing (the house is built when first asked).
FakeSalesTaxRepository _demoSalesTax(DemoFixture fixture) => FakeSalesTaxRepository(
  statedFor: (workspaceId, start, end) => workspaceId == DemoSpaceKey.newYork.id
      ? salesTaxReturnOf(fixture.newYork.money.invoices, start: start, end: end)
      : null,
)..requireSalesTax = (id) => DemoMoneyFunctions(fixture.space(DemoSpaceKey.of(id)).workspaces)
    .require(WorkspaceFeature.salesTax, id, oneOf: const [WorkspacePermission.manageBilling]);

/// The purchase side, the books and the public page of the business [key].
DemoSetupBooks _setupBooks(DemoFixture fixture, DemoSpaceKey key) {
  final stores = fixture.stores.at(key);
  return DemoSetupBooks(
    suppliers: stores.buying.suppliers,
    leases: stores.figures.contracts.lease,
    assets: stores.figures.contracts.assets,
    books: stores.books,
    directory: fixture.directory,
  );
}

/// The purchase side -- suppliers, received supplier invoices, bills and
/// receipts -- seeded for the session's day.

/// What only a server can answer: Demo offers nothing in its place.
List<Override> _serverOnlyOverrides(DemoFixture fixture) => [
  // #3550 — the five kinds and their profiles.
  businessKindRepositoryProvider.overrideWith(
    (ref) => DemoBusinessKindRepository(
      ref.watch(settingsRepositoryProvider),
      ref.watch(workspaceRepositoryProvider).setFeatureFlags,
    ),
  ),
  // #4168 — Me names the kind each business set.
  myBusinessKindsReaderProvider.overrideWith(
    (ref) => DemoMyBusinessKinds(ref.watch(settingsRepositoryProvider), () async => [
      for (final w in await ref.read(myWorkspacesProvider.future)) w.id,
    ]),
  ),
  // #2872/#3963 — the Demo is its own sample data: its one batch is counted
  // from its space, and a fill answers it.
  sampleDataRepositoryProvider.overrideWithValue(
    DemoSampleDataRepository(
      businesses: {
        demoFirstSpaceId,
        for (final listing in fixture.listings) listing.id,
      },
      since: fixture.seededAt,
      counts: () => {
        'members': fixture.workspaces.otherMembers.length + 1,
        'reservations': fixture.reservations.reservations.length,
        'ledger_entries': fixture.money.ledger.length,
      },
    ),
  ),
  // #2581/#3963 — the export snapshot is made from the Demo's own figures.
  biExportRepositoryProvider.overrideWith(
    (ref) => DemoBiExportRepository(
      seats: ref.watch(kpiRepositoryProvider),
      finance: ref.watch(financeKpiRepositoryProvider),
      now: () => fixture.seededAt,
      classes: ref.watch(biBatchReaderProvider),
    ),
  ),
  // #3960 — e-mail is recorded in the session's outbox, never sent.
  reminderMailProvider.overrideWithValue(DemoReminderMail(DemoOutbox.of(fixture))),
  invoiceMailProvider.overrideWithValue(DemoInvoiceMail(DemoOutbox.of(fixture))),
];

/// What the Demo's installation has on. Stated at once and not read: the router is built from the new Me being on, and
/// one built before that was known would be put aside with the page a visitor's link had just opened.
const _demoInstallationFeatures = {'availabilitySearch': true, 'personalShell': true};

/// The overrides that turn a scope into the Demo environment.
///
/// [fixture] is the session's data; a new one is a new session.
List<Override> demoOverrides(DemoFixture fixture) {
  // #1847 — the one in-memory directory behind its three interfaces.
  final directory = fixture.directory;
  return [
      // The clock first: everything the fixture seeded is relative to it,
      // and it stands still on one fixed day, which the Demo bar names.
      ...demoWorkspaceClockOverrides(fixture.seededAt),

      // The repositories. Each of these would otherwise be constructed
      // from `Supabase.instance.client`; inside this scope none of them
      // is, so an external effect is impossible rather than refused.
      authRepositoryProvider.overrideWithValue(fixture.auth), sessionSourceFromAuth, taskContextFromWorkspace, captureReaderNameFromProfile, enabledFeatureKeysFromWorkspace, ...realtimeWiringFromApp, ...recorderTargetsFromApp, ...featureSheetsFromApp, timeDraftsOfVisitFromApp((w, member) => demoTimeDrafts(fixture, w, member)), ...projectsDoorFromApp((sales, bills, ref) => demoProjects(sales, bills, vatPercent: () => fixture.money.defaultVatPercent, visit: fixture, viewer: DemoViewer.of(ref), records: (w) => demoProjectRecords(fixture, ref, w)), schedules: (projects) => demoProjectSchedule(projects, visit: fixture), milestones: demoProjectMilestoneDoor, figures: demoProjectFigureOps), // #2495 #4158
      workbookOriginRepositoryProvider.overrideWithValue(FakeWorkbookOriginRepository()),
      oauthConsentRepositoryProvider.overrideWithValue(FakeOAuthConsentRepository()),
      ...demoAssistantOverrides(fixture), ...demoMoveOverrides(() => fixture.seededAt), // #3962 — assistants
      ...demoOldRecordsOverrides(() => fixture.seededAt),
      // #1829 — Demo names no instance owner: the visitor is not an account.
      instanceRepositoryProvider.overrideWithValue(FakeInstanceRepository(now: fixture.seededAt)),
      // #1625 — Demo's one fictional installation: no server verifies it, and every client borrows the fakes above.
      activeMcpTargetProvider.overrideWith(
        (ref) => fixedMcpTarget(ref, _kDemoInstallationId),
      ),
      // #1656 — Demo lacks nothing locally; #2872 — its setup guide reads
      // each space's own fixture.
      localSetupRepositoryProvider.overrideWith((ref) => _setupGuide(fixture, ref)),
      // #1659 — Demo searches only its own fixture templates.
      templateSearchRepositoryProvider.overrideWithValue(demoTemplateSearch(fixture.workspaces)),
      templateSharingRepositoryProvider.overrideWithValue(demoTemplateSharing(fixture.workspaces)),
      secondFactorRepositoryProvider
          .overrideWithValue(FakeSecondFactorRepository()),
      // The list of spaces is the installation's; everything one space
      // holds answers per space (demo_space_routing.dart).
      workspaceListRepositoryProvider.overrideWithValue(fixture.workspaces..seedReadyMade()),
      ...demoSpaceOverrides(fixture),
      ...demoGuestPassOverrides(fixture), demoCustomerStatementOverride(fixture), demoPeriodCheckOverride(fixture), ...demoTillLayoutOverrides(() => fixture.seededAt), ...demoReceiptPrinterOverrides(), ...demoTillJournalOverrides(fixture.seededAt), // #3308, #3673, #4448, #4368, #4371
      placeFeedbackRepositoryProvider.overrideWithValue(FakePlaceFeedbackRepository()),
      usagePreparationProvider.overrideWithValue(const FakeUsagePreparation()), // #2590
      viesRepositoryProvider.overrideWithValue(demoViesRepository(fixture)), // #2354 #3963
      salesTaxRepositoryProvider.overrideWithValue(_demoSalesTax(fixture)), // #2362 #4009
      ...demoCityCommerceOverrides(fixture), // #2358, #2567, #2573
      taxReferenceRepositoryProvider.overrideWithValue(FakeTaxReferenceRepository()), settingsRepositoryProvider.overrideWith((ref) => FakeSettingsRepository.fromLoader(ref.watch(settingsBundleLoaderProvider), seed: [...demoSettingSeed, ...demoTillSettingSeed])), // #2477 #2484 in memory; #5230 the till's declaration
      profileRepositoryProvider.overrideWithValue(fixture.profiles), memberProfileRepositoryProvider.overrideWithValue(fixture.profiles), privacyRecordRepositoryProvider.overrideWith((ref) => InMemoryPrivacyRecords.starter()), // #2564 #4534
      connectedInstallationsProvider.overrideWith((ref)=>FakeConnectedInstallations()), connectedSourcesProvider.overrideWith((ref) async=>[]), ...demoNoBackendOverrides(), // #3235
      _demoPersonalContext, demoWorkspaceContext(_kDemoInstallationId), savedPlacesStoreProvider.overrideWithValue(fixture.prefs.savedPlaces), discoveryViewStoreProvider.overrideWithValue(fixture.prefs.discoveryView), directoryLocationMemoryProvider.overrideWithValue(fixture.prefs.directoryLocations), // #3684 #2555 — the persona at the fictional installation; saved pages in the session
      // #1834 — Demo never opens another server's sign-in.
      identityConnectorProvider.overrideWithValue(const OfflineIdentityConnector()), workspaceHostRepositoryProvider.overrideWithValue(const LocalOnlyWorkspaceHostRepository()), // #2562 C2c: on its own server only
      // #1847 — public discovery, publication management and participant
      // requests: three interfaces, one in-memory directory.
      publicDiscoveryRepositoryProvider.overrideWith((ref)=>directory),
      publicationRepositoryProvider.overrideWith((ref, _)=>directory),
      directoryParticipantRepositoryProvider.overrideWith((ref)=>directory),
      meRepositoryProvider.overrideWith((ref) => demoMe(fixture)), installationFeaturesProvider.overrideWith((ref) => _demoInstallationFeatures), availabilityAskProvider.overrideWith((ref) => demoAvailabilityAsk(ref.read(clockProvider).now)), meFunctionsRepositoryProvider.overrideWith((ref) => DemoMeFunctions.of(fixture)), meCalendarRepositoryProvider.overrideWith((ref) => DemoMeCalendarRepository(fixture, fixture.stores.home.billingAccess, meetings: DemoMeMeetings.of(fixture), projects: meProjectsFromApp(ref), ownWork: meOwnWorkFromApp(ref))), meMeetingRepositoryProvider.overrideWith((ref) => DemoMeMeetings.of(fixture)), meCalendarFeedRepositoryProvider.overrideWith((ref) => DemoMeCalendarFeedRepository()), linkedMeRepositoryProvider.overrideWith((ref) => FakeLinkedMeRepository()), organisationRepositoryProvider.overrideWith((ref) => FakeOrganisationRepository.from(() => demoOrganisations(fixture.workspaces), businesses: () => demoBusinessesAsHouses(fixture.workspaces), createBusiness: (r) => revealDemoHouse(fixture, name: r.name), onlyHouse: (country: demoHouseCountry, currency: demoHouseCurrency), joinableSource: () => demoJoinableHouses(fixture), join: (id, {required welcome}) => demoJoinHouse(fixture, id, welcome: welcome), welcoming: fixture.houseWelcomes, overviewOf: (organisation, month) => demoOrganisationOverview(fixture, organisation, month))), houseCountryProposalProvider.overrideWithValue(demoHouseCountry), workspaceAccessRepositoryProvider.overrideWith((ref) => demoAccessOf(ref.watch(meRepositoryProvider))), workspaceExportRepositoryProvider.overrideWith((ref) => demoWorkspaceExports(fixture)), // #1823, #2563, #2557 C3
      // #1835 — the visitor's own visits, in memory (#2327: seeded).
      guestParticipationRepositoryProvider.overrideWithValue(fixture.guests),
      ..._demoContacts(fixture), ...demoBusinessesSummaryOverrides(fixture), // #2472 #4621
      // #1824 — the messenger of every server, one in-memory one each.
      // #2327 — this server's is the fixture's, seeded; any other is empty.
      // #2405 — this server named by its origin is this server too, as
      // `ConnectedInstallations.use` reads it: a listed space's inquiry
      // lands in the fixture's messenger.
      messengerRepositoryProvider.overrideWith((ref, source) =>
          source.isEmpty || source == kDemoServerOrigin
              ? fixture.messenger
              : FakeMessengerRepository()),
      invoiceGroupRepositoryProvider.overrideWithValue(fixture.invoiceGroups), accountActivityRepositoryProvider.overrideWithValue(demoActivityRepository(fixture)), selectedWorkspaceAccountActivityRepositoryProvider.overrideWithValue(demoActivityRepository(fixture)), // #2327; no connected host in Demo
      workspaceApplicationRepositoryProvider.overrideWithValue(FakeWorkspaceApplicationRepository()),
      personalPreferencesRepositoryProvider.overrideWithValue(FakePersonalPreferencesRepository()),
      deploymentRepositoryProvider.overrideWithValue(fixture.deployments),
      workspaceFilesRepositoryProvider.overrideWithValue(fixture.files), ...demoKioskOverrides(fixture), // #3675
      workspaceImportRepositoryProvider.overrideWithValue(fixture.imports),
      // #2573 — the demo files no expense request as a purchase document,
      // and the app's opener reads the server: none here.
      eventSourceOpenersProvider.overrideWithValue(const {}),
      // #1918 — capacity over the demo's own plan and bookings.
      kpiRepositoryProvider.overrideWith((ref) => demoCapacityKpi(ref, fixture)),
      ..._serverOnlyOverrides(fixture),
      // #1923 C — saved views live in memory for the demonstration.
      biViewRepositoryProvider.overrideWithValue(fixture.biViews),

      // #1377 — the ways an effect could leave the app, each pointed at
      // something inert. A payment, an invitation, an e-invoice and a
      // webhook all travel through a repository above; what is left is
      // the app's own outward edges, and Demo holds none of them.
      ...realtimeSyncOverrides(fixture.realtime),
      notificationServiceProvider.overrideWithValue(fixture.notifications),
      appBadgeProvider.overrideWithValue(fixture.badge),
      ..._fileOverrides(fixture),
      fileSharerProvider.overrideWithValue(fixture.outward.shareFile),
      textSharerProvider.overrideWithValue(fixture.outward.shareText),
      linkLauncherProvider.overrideWithValue(fixture.outward.openLink), paymentApprovalProvider.overrideWith(demoPaymentApproval(fixture)), // #3961

      // #1564 — the two edges that are neither a repository nor the
      // app's own doing, and so stayed live: the push transport and the
      // registry it writes to. The exemption that covered them claimed
      // the bootstrap never runs; `pushBootstrap` gates on
      // `enabledFeatures`, which in Demo is the fixture's, with
      // `pushNotifications` on.
      pushConnectorProvider.overrideWithValue(fixture.outward.push),
      pushEndpointRepositoryProvider
          .overrideWithValue(fixture.outward.pushEndpoints),

      // #1564, #3726 — the schema probe and the app floor the ROUTER watches:
      // left live, a configured backend could gate an independent Demo.
      ...fixture.outward.compatibilityOverrides,

      // #1564 — every per-device preference, owned by the session.
      //
      // A separate root container does not replace SharedPreferences:
      // each of these resolved to its `Prefs…Store` and wrote to the real
      // app's memory. `DefaultWorkspaceId` was the sharpest — it reads
      // "signed in" from the overridden auth repository, asks the fixture
      // for a server default, gets null and writes it through, and a null
      // write is `prefs.remove`. Entering Demo deleted the member's real
      // default profile.
      localeStoreProvider.overrideWithValue(fixture.prefs.locale),
      themeStoreProvider.overrideWithValue(fixture.prefs.theme),
      navigationStyleStoreProvider
          .overrideWithValue(fixture.prefs.navigationStyle),
      ..._shellPrefOverrides(fixture.prefs),
      pushOptOutStoreProvider.overrideWithValue(fixture.prefs.pushOptOut),
      webMcpSwitchStoreProvider.overrideWithValue(fixture.prefs.webMcpSwitch),
      frontCameraStoreProvider.overrideWithValue(fixture.prefs.frontCamera),
      activeWorkspaceStoreProvider
          .overrideWithValue(fixture.prefs.activeWorkspace),
      defaultWorkspaceStoreProvider
          .overrideWithValue(fixture.prefs.defaultWorkspace),
      defaultLevelStoreProvider.overrideWithValue(fixture.prefs.defaultLevel),
      defaultPeriodStoreProvider.overrideWithValue(fixture.prefs.defaultPeriod),
      notificationFilterStoreProvider.overrideWithValue(fixture.prefs.notificationFilters),
      helpHintStoreProvider.overrideWithValue(fixture.prefs.helpHints),
      spacePrefsStoreProvider.overrideWithValue(fixture.prefs.spacePrefs),
      noteSeenStoreProvider.overrideWithValue(fixture.prefs.noteSeen),
      backendSettingsStoreProvider.overrideWithValue(fixture.prefs.backend),
      // #1650 — the resumable errand is device state too.
      entryIntentStoreProvider.overrideWithValue(fixture.prefs.entryIntent),
      creationDraftStoreProvider.overrideWithValue(fixture.prefs.creationDraft),
      // #1855 — a visitor's interrupted booking stays inside the
      // demonstration, scoped to its own synthetic account and server.
      bookingIntentStoreProvider.overrideWithValue(fixture.prefs.bookingIntents),
      bookingIntentScopeProvider.overrideWithValue(
        const BookingIntentScope(account: 'demo-visitor', origin: 'demo://'),
      ),
      // The file cache is device state too: the real one writes the
      // demonstration's synthetic rows to the device filesystem.
      cacheStoreProvider.overrideWithValue(fixture.prefs.cache),
    ];
}

/// #1625 — Demo's fictional installation id (never a real server's).
const _kDemoInstallationId = kDemoInstallationId;

/// #2472 — this server's directory is both spaces' cast, read at each
/// call so a persona switch is followed; any other server's is empty.
List<Override> _demoContacts(DemoFixture fixture) => [
  accountContactRepositoryProvider.overrideWith(
    (ref, source) => FakeAccountContactRepository()
      ..reachableOf = source.isEmpty || source == kDemoServerOrigin
          ? () => demoReachablePeople(fixture.actor.memberId)
          : null,
  ),
  demoPersonalDirectory(
    () => demoReachablePeople(fixture.actor.memberId),
    demoDirectoryGroups,
    testSides: () => fixture.workspaces.testSideIds,
  ), // (P)
];

/// The visitor's personal context: the demonstration's persona at its one
/// fictional installation. The real provider reads the installation row of
/// the device's server, which a demonstration never touches.
final Override _demoPersonalContext = personalContextProvider.overrideWith(
  (ref) async {
    final subject = await ref.watch(sessionStateProvider.future);
    if (subject == null) return null;
    return PersonalContext(
      identity: CanonicalIdentity(
        issuer: '$kDemoServerOrigin/auth/v1',
        subject: subject,
      ),
      homeInstallationId: _kDemoInstallationId,
      personalLocalUserId: subject,
      personalEpoch: 1,
    );
  },
);

/// The local saves Demo keeps inert, and (#3613) the folder a desktop save
/// dialog starts in, a device preference that is the demonstration's.
List<Override> _fileOverrides(DemoFixture fixture) => [
  fileSaverProvider.overrideWithValue(fixture.outward.saveFile),
  typedFileSaverProvider.overrideWithValue(fixture.outward.saveFileTyped),
  saveFolderStoreProvider.overrideWithValue(fixture.prefs.saveFolder),
];

/// How the shell and the desk are drawn on this device (the bar swiped
/// away, the swipe hint seen, the rail, #3607's record pane widths), on
/// the fixture like every other device value.
List<Override> _shellPrefOverrides(DemoDevicePrefs prefs) => [
  shellBarHiddenStoreProvider.overrideWithValue(prefs.shellBarHidden),
  shellSwipeCoachStoreProvider.overrideWithValue(prefs.shellSwipeCoach),
  deskRailCollapsedStoreProvider.overrideWithValue(prefs.deskRailCollapsed),
  paneWidthStoreProvider.overrideWithValue(prefs.paneWidths),
  mainActivityFirstStoreProvider.overrideWithValue(prefs.mainActivityFirst),
  scanPrefsStoreProvider.overrideWithValue(prefs.scanPrefs),
  pushAddressStoreProvider.overrideWithValue(prefs.pushAddress),
  pairingWaitsStoreProvider.overrideWithValue(prefs.pairingWaits),
  recoveryWaitsStoreProvider.overrideWithValue(prefs.recoveryWaits),
  readyWaitsStoreProvider.overrideWithValue(prefs.readyWaits),
];
