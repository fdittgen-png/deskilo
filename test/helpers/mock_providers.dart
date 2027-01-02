// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:ui' show Locale;

import 'package:deskilo/app/attention_wiring.dart';
import 'package:deskilo/app/country_coverage_wiring.dart';
import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/app/demo_old_records.dart';
import 'package:deskilo/app/demo_workspace_clock.dart';
import 'package:deskilo/app/feature_sheets_wiring.dart';
import 'package:deskilo/app/member_roles_wiring.dart';
import 'package:deskilo/app/opening_route.dart';
import 'package:deskilo/app/overview_today_wiring.dart';
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/app/record_joining/record_joining_providers.dart';
import 'package:deskilo/app/recorder_target_wiring.dart';
import 'package:deskilo/app/route_classes.dart' show kDefaultHome;
import 'package:deskilo/app/setup_step_values_wiring.dart';
import 'package:deskilo/app/shell/desk_navigation.dart';
import 'package:deskilo/app/shell/main_activity_device.dart';
import 'package:deskilo/app/shell/shell_bar_visibility.dart';
import 'package:deskilo/app/shell/shell_drawer.dart' show navigationDefaultProvider;
import 'package:deskilo/app/take_on_wiring.dart';
import 'package:deskilo/app/whatsapp_groups_wiring.dart' show whatsappGroupsListFromApp;
import 'package:deskilo/core/backend/app_floor.dart';
import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/backend/connected_installation_providers.dart';
import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/backend/installation_schema.dart';
import 'package:deskilo/core/backend/kiosk_credential_store.dart';
import 'package:deskilo/core/backend/operation_context.dart' as personal;
import 'package:deskilo/core/backend/schema_version.dart';
import 'package:deskilo/core/backend/secondary_federation.dart';
import 'package:deskilo/core/badge/app_badge.dart';
import 'package:deskilo/core/cache/cache_store.dart';
import 'package:deskilo/core/capture/capture_protection.dart';
import 'package:deskilo/core/capture/capture_providers.dart';
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/action_confirmation_repository.dart';
import 'package:deskilo/core/demo/data/auth_repository.dart';
import 'package:deskilo/core/demo/data/company_lookup_repository.dart';
import 'package:deskilo/core/demo/data/connected_installations.dart';
import 'package:deskilo/core/demo/data/demo_kiosk_devices.dart';
import 'package:deskilo/core/demo/data/demo_record_joinings.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart' show InMemoryMainActivityFirstStore, InMemoryPushAddressStore;
import 'package:deskilo/core/demo/data/fake_organisation_repository.dart';
import 'package:deskilo/core/demo/data/fake_party_links.dart';
import 'package:deskilo/core/demo/data/fake_remote_links.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/core/demo/data/fake_stopped_outside.dart';
import 'package:deskilo/core/demo/data/fake_workspace_templates.dart';
import 'package:deskilo/core/demo/data/finance_kpi_repository.dart'
    show DemoRecordedPaymentsRepository;
import 'package:deskilo/core/demo/data/guest_participation_repository.dart';
import 'package:deskilo/core/demo/data/identity_binding_repository.dart';
import 'package:deskilo/core/demo/data/instance_repository.dart';
import 'package:deskilo/core/demo/data/invoice_group_repository.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/demo/data/mcp_admin_repository.dart';
import 'package:deskilo/core/demo/data/mcp_connection_repository.dart';
import 'package:deskilo/core/demo/data/mcp_onboarding_repository.dart';
import 'package:deskilo/core/demo/data/me_repository.dart';
import 'package:deskilo/core/demo/data/messenger_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_charge_bills.dart';
import 'package:deskilo/core/demo/data/money/demo_credit_moves.dart';
import 'package:deskilo/core/demo/data/money/demo_invoice_original_repository.dart';
import 'package:deskilo/core/demo/data/money/demo_settlement_reviews.dart';
import 'package:deskilo/core/demo/data/money/demo_small_business_turnover.dart';
import 'package:deskilo/core/demo/data/oauth_consent_repository.dart';
import 'package:deskilo/core/demo/data/offline_identity_connector.dart';
import 'package:deskilo/core/demo/data/personal_message_directory_repository.dart';
import 'package:deskilo/core/demo/data/personal_preferences_repository.dart';
import 'package:deskilo/core/demo/data/place_feedback_repository.dart';
import 'package:deskilo/core/demo/data/plan_resource_repository.dart';
import 'package:deskilo/core/demo/data/provider_fee_repository.dart';
import 'package:deskilo/core/demo/data/public_directory_repository.dart';
import 'package:deskilo/core/demo/data/stores.dart';
import 'package:deskilo/core/demo/data/template_search_repository.dart';
import 'package:deskilo/core/demo/data/usage_preparation.dart';
import 'package:deskilo/core/demo/data/workbook_origin_repository.dart';
import 'package:deskilo/core/demo/data/workspace_application_repository.dart';
import 'package:deskilo/core/demo/data/workspace_fields_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/instance/app_compatibility.dart';
import 'package:deskilo/core/instance/schema_compatibility.dart';
import 'package:deskilo/core/locale/device_locale.dart';
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/look_providers.dart';
import 'package:deskilo/core/navigation/navigation_style.dart';
import 'package:deskilo/core/navigation/routes.dart' show kHomeAddress;
import 'package:deskilo/core/nfc/nfc_uid_reader.dart';
import 'package:deskilo/core/notifications/notification_providers.dart';
import 'package:deskilo/core/notifications/notification_service.dart';
import 'package:deskilo/core/parties/record_joining.dart';
import 'package:deskilo/core/privacy/switcher_cover.dart';
import 'package:deskilo/core/push/push_address_store.dart';
import 'package:deskilo/core/realtime/realtime_providers.dart';
import 'package:deskilo/core/realtime/realtime_sync.dart';
import 'package:deskilo/core/scan/front_camera.dart';
import 'package:deskilo/core/scan/qr_scan_widget.dart';
import 'package:deskilo/core/share/file_sharer.dart';
import 'package:deskilo/core/storage/active_workspace_store.dart';
import 'package:deskilo/core/storage/booking_intent_store.dart';
import 'package:deskilo/core/storage/entry_intent_store.dart';
import 'package:deskilo/core/storage/help_hint_store.dart';
import 'package:deskilo/core/storage/note_seen_store.dart';
import 'package:deskilo/core/storage/notification_filter_store.dart';
import 'package:deskilo/core/storage/pane_width_store.dart';
import 'package:deskilo/core/storage/resume_place_store.dart';
import 'package:deskilo/core/storage/space_prefs_store.dart';
import 'package:deskilo/core/storage/start_page_store.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/auth/domain/auth_repository.dart';
import 'package:deskilo/features/auth/domain/oauth_consent.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/auth/providers/oauth_consent_providers.dart';
import 'package:deskilo/features/calendar/domain/calendar_repository.dart';
import 'package:deskilo/features/calendar/providers/calendar_providers.dart';
import 'package:deskilo/features/directory/data/directory_lookups.dart';
import 'package:deskilo/features/directory/domain/directory_location_memory.dart';
import 'package:deskilo/features/directory/domain/discovery_view.dart';
import 'package:deskilo/features/directory/domain/personal_message_directory.dart';
import 'package:deskilo/features/directory/domain/saved_place.dart';
import 'package:deskilo/features/directory/providers/directory_location_providers.dart';
import 'package:deskilo/features/directory/providers/directory_providers.dart';
import 'package:deskilo/features/directory/providers/discovery_view_providers.dart';
import 'package:deskilo/features/directory/providers/messenger_providers.dart';
import 'package:deskilo/features/directory/providers/personal_directory_providers.dart';
import 'package:deskilo/features/directory/providers/saved_places_providers.dart';
import 'package:deskilo/features/events/domain/event_repository.dart';
import 'package:deskilo/features/events/providers/attention_providers.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/help/domain/guide_index.dart';
import 'package:deskilo/features/help/providers/help_providers.dart';
import 'package:deskilo/features/mcp/providers/assistant_setup_providers.dart';
import 'package:deskilo/features/mcp/providers/business_move_providers.dart';
import 'package:deskilo/features/mcp/providers/mcp_providers.dart';
import 'package:deskilo/features/mcp/providers/old_records_providers.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:deskilo/features/members/data/in_memory_whatsapp_groups.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/providers/whatsapp_group_providers.dart';
import 'package:deskilo/features/money/domain/accounting_export_profile.dart';
import 'package:deskilo/features/money/domain/credit_move.dart';
import 'package:deskilo/features/money/domain/credit_product.dart';
import 'package:deskilo/features/money/domain/customer_contact.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';
import 'package:deskilo/features/money/domain/invoice_action_commands.dart';
import 'package:deskilo/features/money/domain/invoice_original.dart';
import 'package:deskilo/features/money/domain/payment_term_profile.dart';
import 'package:deskilo/features/money/domain/recorded_payments.dart'
    show RecordedPaymentsRepository;
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/domain/settlement_fetch.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/money/domain/usage_record.dart';
import 'package:deskilo/features/money/domain/vat_filing_profile.dart';
import 'package:deskilo/features/money/providers/account_activity_providers.dart';
import 'package:deskilo/features/money/providers/accounting_export_profile_providers.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/charge_bill_providers.dart';
import 'package:deskilo/features/money/providers/company_lookup_providers.dart';
import 'package:deskilo/features/money/providers/credit_move_providers.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/expense_category_providers.dart';
import 'package:deskilo/features/money/providers/goods_with_customer_providers.dart';
import 'package:deskilo/features/money/providers/invoice_group_providers.dart';
import 'package:deskilo/features/money/providers/invoice_original_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/payment_term_profile_providers.dart';
import 'package:deskilo/features/money/providers/provider_fee_providers.dart';
import 'package:deskilo/features/money/providers/recorded_payments_providers.dart'
    show recordedPaymentsRepositoryProvider;
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:deskilo/features/money/providers/settlement_review_providers.dart';
import 'package:deskilo/features/money/providers/small_business_providers.dart';
import 'package:deskilo/features/money/providers/supplier_contact_providers.dart';
import 'package:deskilo/features/money/providers/usage_read_providers.dart';
import 'package:deskilo/features/money/providers/use_catalogue_providers.dart';
import 'package:deskilo/features/money/providers/vat_filing_profile_providers.dart';
import 'package:deskilo/features/money/providers/vies_providers.dart';
import 'package:deskilo/features/plan/domain/accessory_repository.dart';
import 'package:deskilo/features/plan/domain/charging_station_repository.dart';
import 'package:deskilo/features/plan/domain/floor_plan_repository.dart';
import 'package:deskilo/features/plan/providers/accessory_providers.dart';
import 'package:deskilo/features/plan/providers/charging_station_providers.dart';
import 'package:deskilo/features/plan/providers/default_level_controller.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/profile/domain/privacy_records.dart';
import 'package:deskilo/features/profile/domain/profile_repository.dart';
import 'package:deskilo/features/profile/providers/personal_preferences_providers.dart';
import 'package:deskilo/features/profile/providers/profile_providers.dart';
import 'package:deskilo/features/reservations/domain/booking_intent.dart';
import 'package:deskilo/features/reservations/domain/place_feedback.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:deskilo/features/reservations/providers/default_period_controller.dart';
import 'package:deskilo/features/reservations/providers/place_feedback_providers.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/domain/session_engagement_choice.dart' show SessionEngagementPort;
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/task_recorder/providers/recordings_on_device.dart';
import 'package:deskilo/features/visits/providers/visits_providers.dart';
import 'package:deskilo/features/workspace/application/creation_intent.dart';
import 'package:deskilo/features/workspace/application/pending_invitation.dart';
import 'package:deskilo/features/workspace/application/template_compare.dart';
import 'package:deskilo/features/workspace/domain/bi_saved_view.dart';
import 'package:deskilo/features/workspace/domain/deployment.dart';
import 'package:deskilo/features/workspace/domain/kiosk_device.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_customers.dart';
import 'package:deskilo/features/workspace/domain/kpi_items.dart';
import 'package:deskilo/features/workspace/domain/kpi_projects.dart';
import 'package:deskilo/features/workspace/domain/kpi_sales.dart';
import 'package:deskilo/features/workspace/domain/kpi_vendors.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/features/workspace/domain/workspace_export_bundle.dart';
import 'package:deskilo/features/workspace/domain/workspace_fields_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_host.dart';
import 'package:deskilo/features/workspace/domain/workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_roles_repository.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/features/workspace/providers/businesses_summary_providers.dart' show startPageStoreProvider;
import 'package:deskilo/features/workspace/providers/customer_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/deployment_providers.dart';
import 'package:deskilo/features/workspace/providers/instance_providers.dart';
import 'package:deskilo/features/workspace/providers/item_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/kiosk_device_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/local_setup_providers.dart';
import 'package:deskilo/features/workspace/providers/organisation_providers.dart';
import 'package:deskilo/features/workspace/providers/project_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/sales_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/stopped_outside_providers.dart';
import 'package:deskilo/features/workspace/providers/template_search_providers.dart';
import 'package:deskilo/features/workspace/providers/vendor_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_application_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_clock_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_fields_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_files_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_host_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_roles_providers.dart';
import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:flutter/widgets.dart' show Center, Color, ColoredBox, Text, Widget;
import 'package:flutter_riverpod/misc.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;
import 'package:timezone/timezone.dart' as tz;

import 'class_book.dart';
import 'demo_money.dart';
import 'fake_accessory_repository.dart';
import 'fake_calendar_repository.dart';
import 'fake_credit_repository.dart';
import 'fake_deployment_repository.dart';
import 'fake_event_repository.dart';
import 'fake_floor_plan_repository.dart';
import 'fake_my_waiting.dart';
import 'fake_notification_service.dart';
import 'fake_pref_stores.dart';
import 'fake_profile_repository.dart';
import 'fake_realtime_sync.dart';
import 'fake_reservation_repository.dart';
import 'fake_vies_repository.dart';
import 'in_memory_default_level_store.dart';
import 'in_memory_fakes.dart';
import 'in_memory_feature_choices.dart';
import 'in_memory_feature_records.dart';
import 'memory_recorder_log_backend.dart';
import 'no_credit_note_goods.dart';
import 'no_goods_with_customer.dart';
import 'readiness_only_issue_drafts.dart';
import 'room_hire_fake.dart';
import 'test_clock.dart';
import 'test_workspace_context.dart';
import 'unavailable_kpi_repository.dart';

export 'package:deskilo/core/demo/data/auth_repository.dart';
export 'package:deskilo/core/demo/data/guest_participation_repository.dart';
export 'package:deskilo/core/demo/data/me_repository.dart';
export 'package:deskilo/core/demo/data/messenger_repository.dart';
export 'package:deskilo/core/demo/data/stores.dart';
export 'package:deskilo/core/demo/data/workspace_repository.dart';

export 'test_clock.dart' show kTestNow, kTestPeriod;



/// Baseline overrides for widget tests: a signed-in user who is the owner
/// of one workspace. Always start from these and add feature-specific
/// overrides on top.
/// In-memory [DevModeStore] — the settings toggle without the platform
/// channel. Default OFF, like a fresh install; tests exercising

/// #1625 — the installation every standard test's MCP target is on.
const kTestInstallationId = '00000000-0000-4000-8000-0000000071e5';

/// The typed twin of an untyped test saver: a string answer is a file the
/// person can find, null a failure — what the untyped fakes always meant.
/// A fake that throws keeps throwing, so a test of a failed save still
/// sees the failure.
TypedFileSaver typedSaverOf(FileSaver saver) =>
    ({required bytes, required fileName}) async {
      final path = await saver(bytes: bytes, fileName: fileName);
      return path == null ? const SaveFailed() : SavedFile(path);
    };

/// #3647 — the formats a fixture's dates and times are written in, for a
/// test that builds its own providers: the default format now follows the
/// device, so a test that pins nothing reads the runner's region.
List<Override> formatPinOverrides({String locale = 'en_GB'}) {
  final format = AppFormat(
    locale: locale,
    currencyCode: 'EUR',
    clock: ClockPref.h24,
    weekStart: WeekStartPref.monday,
  );
  return [
    appFormatProvider.overrideWithValue(format),
    personalFormatProvider.overrideWithValue(format),
  ];
}

List<Override> standardTestOverrides({
  // real time for every test business, unless a test about the chosen date brings its own
  WorkspaceClockRepository? workspaceClocks,
  // none unless a test about them brings its own
  WhatsappGroupRepository? whatsappGroups,
  RecordJoinings? recordJoinings,
  /// The process-wide client of the test, which the selected workspace's
  /// context registers as its own; a client that refuses every call unless
  /// a test brings one (one that counts its uses, say).
  SupabaseClient? client,
  /// #3556 — the person's own groups of invoices; none unless a test brings
  /// some, and the personal home's installation they name.
  FakeInvoiceGroupRepository? invoiceGroups,
  String? homeInstallation,
  /// #4007 — the person's organisations; none unless a test gives some.
  FakeOrganisationRepository? organisations,
  FakeMyWaiting? waiting,
  // #3853 — a test of the stored originals brings its own store.
  InvoiceOriginalRepository? invoiceOriginals,
  ExpenseCategoryRepository? expenseCategories,
  ServiceCategoryRepository? serviceCategories,
  AccountingExportProfileRepository? accountingExportProfiles,
  ProviderFeeRepository? providerFees,
  PrivacyRecordRepository? privacyRecords,
  VatFilingProfileRepository? vatFilingProfiles,
  PaymentTermProfileRepository? paymentTermProfiles,
  // #4718 -- the one catalogue; empty unless a test gives one
  UseCatalogueRepository? useCatalogue,
  SupplierContactRepository? supplierContacts,
  // the persons known at the customers; none unless a test gives some
  CustomerContactRepository? customerContacts,

  /// The links of the teachers and suppliers; none unless a test brings its own.
  FakePartyLinkRepository? partyLinks,
  // #3630 -- the rooms and practitioners; none unless a test gives some
  SessionResourceRepository? sessionResources,
  // the sessions waiting for their engagement; none unless a test gives some
  SessionEngagementPort? sessionEngagements,
  SessionTimetableRepository? sessionTimetable,
  // how many records each function has; none unless a test says so
  FeatureRecordsReader? featureRecords,
  // who chose each switch; nobody is named unless a test says so
  FeatureChoicesReader? featureChoices,
  // #3633 -- the passes and memberships; none unless a test gives some
  SessionProductRepository? sessionProducts,
  // #3632 -- the bookings; the Demo's book on the test clock unless a test gives one
  SessionBookingPort? sessionBooking,
  // what the classes cost; nothing is priced unless a test says so
  ClassPricePort? classPrices,
  SessionRosterPort? sessionRoster,
  // the requests to join a class: the Demo's over the book above, decided by nobody unless a test gives its own
  SessionJoinRequestPort? sessionJoinRequests,
  // the rooms reserved: none unless a test gives a store
  SessionRoomReservationPort? sessionRoomReservations,
  // #3587 — a test of the payments read brings its own; else the Demo's
  // reader over the money fake.
  RecordedPaymentsRepository? recordedPayments,
  // #3349 — a test of the credit move brings its own; else the Demo's.
  CreditMoveRepository? creditMoves,
  // the receipted acts on invoices, for a test of what the server answers them; else the Demo's.
  InvoiceActionCommands? invoiceActions,
  // the turnover of a small business as a test's server answers it; else the Demo's
  SmallBusinessTurnoverReader? smallBusinessTurnover,
  // #3510 — no settlement report waits for review unless a test brings one.
  SettlementReviews? settlementReviews,
  FakeMeRepository? me,
  FakeLinkedMeRepository? linkedMe,
  // #2590 — a test of the usage month's preparation brings its own.
  UsagePreparation? usagePreparation,
  // #1835 — the account's guest visits; none unless a test seeds them.
  FakeGuestParticipationRepository? guestVisits,
  FakeWorkspaceApplicationRepository? applications,
  FakeAccountActivityRepository? accountActivity,
  FakeDirectoryRepository? directory,
  List<ConnectedInstallation> connectedSources = const [],
  // #2562 C2c — a real pool over an in-memory wire, when a test needs one.
  ConnectedInstallations? connectedInstallations,
  WorkspaceHostRepository? workspaceHosts,
  IdentityConnector? identityConnector,
  FakeAccountContactRepository? contacts,
  // #2472 (P) — the personal home's directory; by default a home without
  // the reader, so a test of the per-server directory keeps it.
  PersonalMessageDirectoryRepository? personalDirectory,
  // #1824 — the messenger per server: '' is this one.
  FakeMessengerRepository? messenger,
  Map<String, FakeMessengerRepository> messengers = const {},
  CaptureProtection? capture,
  FakePersonalPreferencesRepository? personalPreferences,
  // #1150 — most fixtures were written against workspace wall time (the
  // app's default); a few against the device's. Each test says which.
  TimeZoneMode timeZoneMode = TimeZoneMode.workspace,
  // A test of the format CONTROLLER itself needs the real provider, not
  // a pinned value.
  bool pinFormats = true,
  Clock? clock,
  bool devMode = false,
  BackendSettingsStore? backendSettings,
  EntryIntentStore? entryIntent,
  ResumePlaceStore? resumePlaces,
  SpacePrefsStore? spacePrefs,
  CreationDraftStore? creationDraft,
  PendingInvitationStore? pendingInvitation,
  FakeActionConfirmationRepository? actionConfirmations,
  FakeMcpConnectionRepository? mcpConnections,
  OAuthConsentRepository? oauthConsent,
  FakeMcpAdminRepository? mcpAdmin,
  FakeMcpOnboardingRepository? mcpOnboarding,
  FakeInstanceRepository? instance,
  FakeStoppedOutside? stoppedOutside,
  FakeBusinessMoveRepository? businessMove,
  FakeOldRecordsRepository? oldRecords,
  bool severalMoveServers = false,
  FakeRemoteLinks? remoteLinks,
  FakeRemoteOrders? remoteOrders,
  FakeLocalSetupRepository? localSetup,
  FakeTemplateSearchRepository? templateSearch,
  FakeTemplateSharing? templateSharing,
  FakeIdentityBindingRepository? identityBinding,
  FakeSecondFactorRepository? secondFactor,
  AuthRepository? auth,
  WorkspaceRepository? workspace,
  FloorPlanRepository? floorPlan,
  ChargingStationRepository? chargingStations,
  BiViewRepository? biViews,
  FinanceKpiRepository? financeKpis,
  CustomerKpiRepository? customerKpis,
  VendorKpiRepository? vendorKpis,
  SalesKpiRepository? salesKpis,
  ItemKpiRepository? itemKpis,
  ProjectKpiRepository? projectKpis,
  AccessoryRepository? accessories,
  PlaceFeedbackRepository? placeFeedback,
  ReservationRepository? reservations,
  BookingIntentStore? bookingIntents,
  EventRepository? events,
  CalendarRepository? calendar,
  DemoMoney? money,
  CreditRepository? credits,
  NotificationService? notifications,
  ActiveWorkspaceStore? activeWorkspace,
  FakeQrScanner? qrScan,
  DefaultWorkspaceStore? defaultWorkspace,
  DefaultLevelStore? defaultLevel,
  DefaultPeriodStore? defaultPeriod,
  ProfileRepository? profile,
  NfcUidReader? nfc,
  FrontCameraStore? frontCamera,
  FileSharer? fileSharer,
  RealtimeSync? realtime,
  FakeAppBadge? badge,
  NoteSeenStore? noteSeen,
  UpdateSeenStore Function(String)? updateSeenStore,
  NotificationFilterStore? notificationFilters,
  HelpHintStore? helpHints,
  SavedPlacesStore? savedPlaces,
  /// The id of the installation the person is signed in to, as a link names it.
  String signedInAt = 'inst-test',
  DiscoveryViewStore? discoveryView,
  ShellFlagStore? shellBarHidden,
  ShellFlagStore? shellSwipeCoach,
  ShellFlagStore? deskRailCollapsed,
  NavigationStyleStore? navigationStyle,
  DeploymentRepository? deployment,
  SchemaVersionSource? schemaVersion,
  AppFloorSource? appFloor,
  InstallationSchemaSource? installationSchema,
  WorkspaceFilesRepository? workspaceFiles,
  WorkspaceFieldsRepository? fields,
  WorkspaceRolesRepository? roles,
  Locale? deviceLocale,
  KioskDeviceRepository? kioskDevices,
  KioskCredentialStore? kioskCredentials,
  // #4834 — the guide the app's search reads; empty unless a test brings
  // one (the bundled guide comes through the asset bundle, which a
  // widget test's fake time never answers).
  GuideIndex? guide,
  /// Whether the app is opened by a link to the plan, where most tests start
  /// whoever the person is. A link a test gives the platform wins; false: the
  /// app is only started, and opens on the person's own start page.
  bool opensOnPlan = true,
}) {
  // One home messenger per scope, so a rebuilt provider keeps its state.
  final homeMessenger = messenger ?? FakeMessengerRepository();
  final meFake = me ?? FakeMeRepository();
  final directoryFake = directory ?? FakeDirectoryRepository();
  final workspaceRepo = () {
    final repo = workspace ?? FakeWorkspaceRepository.withWorkspace();
    if (devMode && repo is FakeWorkspaceRepository) repo.applyDevMode(enabled: true);
    return repo;
  }();
  final planRepo = floorPlan ?? FakeFloorPlanRepository();
  final moneyRepo = money ?? DemoMoney();
  return [
    lookPlacesProvider.overrideWith((_) async => const LookOffer(scenarios: [])), // a server that shows no examples
    whatsappGroupRepositoryProvider.overrideWithValue(whatsappGroups ?? InMemoryWhatsappGroups(const [], me: () => null, isMeant: (_) => false, manages: () => true)),
    whatsappAudienceChoicesProvider.overrideWith((ref, of) async => const {}),
    whatsappGroupsListFromApp,
    featureRecordsReaderProvider.overrideWithValue(featureRecords ?? InMemoryFeatureRecords()),
    featureChoicesReaderProvider.overrideWithValue(featureChoices ?? InMemoryFeatureChoices()),
    if (opensOnPlan)
      openingRouteProvider.overrideWith((ref) {
        final asked = platformOpeningRoute();
        return asked.path.isEmpty || asked.path == kHomeAddress ? Uri(path: kDefaultHome) : asked;
      }),
    guideIndexProvider.overrideWith(
      (ref, languageCode) async => guide ?? GuideIndex.parse(''),
    ),
    // No disk in a widget test: a recording lives in memory.
    recorderLogBackendProvider.overrideWithValue(MemoryRecorderLogBackend()),
    // #4512 — the business's expense categories, in memory: the five a business starts with.
    expenseCategoryRepositoryProvider.overrideWith((ref) => expenseCategories ?? InMemoryExpenseCategories()),
    serviceCategoryRepositoryProvider.overrideWith((ref) => serviceCategories ?? InMemoryServiceCategories()),
    accountingExportProfileRepositoryProvider.overrideWith((ref) => accountingExportProfiles ?? InMemoryAccountingExportProfiles()),
    providerFeeRepositoryProvider.overrideWith((ref) => providerFees ?? FakeProviderFeeRepository(today: DateTime(2026, 7, 15))),
    privacyRecordRepositoryProvider.overrideWith((ref) => privacyRecords ?? InMemoryPrivacyRecords()),
    vatFilingProfileRepositoryProvider.overrideWith((ref) => vatFilingProfiles ?? InMemoryVatFilingProfiles()),
    // #4522 — the business's payment-term profiles, in memory: none until a test gives some.
    paymentTermProfileRepositoryProvider.overrideWith((ref) => paymentTermProfiles ?? InMemoryPaymentTermProfiles()),
    useCatalogueRepositoryProvider.overrideWith((ref) => useCatalogue ?? InMemoryUseCatalogue()),
    sessionResourceRepositoryProvider.overrideWith(
      (ref) => sessionResources ?? InMemorySessionResources(offered: (_, _) async => false),
    ),
    // #4352 -- the practitioners' engagements: those the given resources keep, else none
    practitionerEngagementReaderProvider.overrideWith(
      (ref) => switch (sessionResources) {
        InMemorySessionResources(:final engagements?) => engagements,
        _ => InMemoryPractitionerEngagements(),
      },
    ),
    // the sessions waiting for their engagement: none unless a test gives some, over the same engagements
    sessionEngagementPortProvider.overrideWith(
      (ref) => sessionEngagements ??
          InMemorySessionEngagements(engagements: ref.watch(practitionerEngagementReaderProvider), now: DateTime.now),
    ),
    // #3631 -- the timetable, in memory: none until a test gives some.
    sessionTimetableRepositoryProvider.overrideWith(
      (ref) => sessionTimetable ?? InMemorySessionTimetable(today: () => DateTime(2026, 3, 2), location: () => tz.UTC),
    ),
    sessionProductRepositoryProvider.overrideWith((ref) => sessionProducts ?? InMemorySessionProducts()), // #3633
    sessionBookingPortProvider.overrideWith((ref) => sessionBooking ?? classBook(() => kTestNow)),
    classPricePortProvider.overrideWith(
      (ref) => classPrices ?? InMemoryClassPrices(ref.watch(sessionBookingPortProvider), (_, _) async => null),
    ),
    // no test reaches the server's requests by accident
    sessionJoinRequestPortProvider.overrideWith(
      (ref) => sessionJoinRequests ?? DemoSessionJoinRequests(
        switch (ref.watch(sessionBookingPortProvider)) {
          final DemoSessionBooking book => book,
          _ => classBook(() => kTestNow),
        },
        me: () => ref.read(myMemberProvider).value?.id ?? '',
        decides: () => false,
        now: () => kTestNow,
      ),
    ),
    // no test reaches the server's room reservations by accident
    sessionRoomReservationPortProvider.overrideWith(
      (ref) => sessionRoomReservations ?? InMemorySessionRoomReservations(
        rooms: (ws) => ref.read(sessionRoomsProvider(ws).future),
        caller: (_) => (manages: false, reserves: false, practitionerId: null),
        now: () => kTestNow,
        wall: (at) => at.toUtc(),
      ),
    ),
    sessionRoomHirePortProvider.overrideWith((ref) => roomHireOver(ref.watch(sessionRoomReservationPortProvider))),
    // #3635 — no test reaches the server's roster by accident
    sessionRosterPortProvider.overrideWith(
      (ref) => sessionRoster ?? InMemorySessionRoster(sessions: const [], mine: const {}, now: () => kTestNow),
    ),
    supplierContactRepositoryProvider.overrideWith((ref) => supplierContacts ?? InMemorySupplierContacts()),
    customerContactRepositoryProvider.overrideWith((ref) => customerContacts ?? InMemoryCustomerContacts()),
    // #3853 — the stored originals of the invoices, in memory.
    invoiceOriginalRepositoryProvider.overrideWithValue(
      invoiceOriginals ??
          DemoInvoiceOriginalRepository(
            storedBy: () => null,
            now: () => DateTime.utc(2026),
          ),
    ),
    // #1150 — a 24-hour clock for every test: `ClockPref.auto` renders
    // "8:00 AM" under en_US, which is right for that member and wrong for
    // a fixture that pins "08:00". The app honours the preference; the
    // tests pin one.
    if (pinFormats) ...[
      appFormatProvider.overrideWithValue(
        AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24, timeZoneMode: timeZoneMode, weekStart: WeekStartPref.monday),
      ),
      // #3647 — a personal surface reads the person's format directly.
      personalFormatProvider.overrideWithValue(
        AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24, timeZoneMode: timeZoneMode, weekStart: WeekStartPref.monday),
      ),
    ],
    // #1303 — a fixed device locale: onboarding seeds its country from it,
    // and a test must not depend on the machine running it.
    deviceLocaleProvider.overrideWithValue(deviceLocale ?? const Locale('de', 'DE')),
    // #1310 — the workspace's stored files, in memory.
    workspaceFilesRepositoryProvider
        .overrideWithValue(workspaceFiles ?? FakeWorkspaceFiles()),
    // #3675 — the business's kiosks, and this device's enrolment, in
    // memory: no test writes the platform's secure storage.
    kioskDeviceRepositoryProvider.overrideWithValue(
      kioskDevices ?? DemoKioskDevices(workspaceId: 'ws', today: kTestNow),
    ),
    kioskCredentialStoreProvider.overrideWithValue(
      kioskCredentials ?? InMemoryKioskCredentialStore(),
    ),
    // Every test business has real time; a test about the chosen date brings its own.
    workspaceClockRepositoryProvider.overrideWith(
      (ref) => workspaceClocks ?? DemoWorkspaceClockRepository(now: ref.watch(realClockProvider).now),
    ),
    clockHeaderProvider.overrideWithValue(null), // no server a call could tell its date to, as in the Demo
    // #1288 — the workspace's own questions, in memory.
    workspaceFieldsRepositoryProvider
        .overrideWithValue(fields ?? FakeWorkspaceFields()),
    // #1528 — the roles a workspace defined itself, in memory.
    workspaceRolesRepositoryProvider
        .overrideWithValue(roles ?? FakeWorkspaceRoles()),
    // #1312 — the server answers with exactly this app's schema, so no
    // test is sent to the update screen unless it says otherwise.
    schemaVersionSourceProvider.overrideWithValue(
        schemaVersion ?? const FixedSchemaVersionSource(requiredSchemaVersion)),
    appFloorSourceProvider
        .overrideWithValue(appFloor ?? const FixedAppFloorSource(null)),
    // #3729 — a workspace's installation runs this build's schema unless a
    // test says otherwise.
    installationSchemaSourceProvider.overrideWithValue(
        installationSchema ?? const FixedInstallationSchemaSource()),
    // #969/#970 — the per-device preferences, in memory by default.
    navigationStyleStoreProvider.overrideWithValue(
        navigationStyle ?? InMemoryNavigationStyleStore()),
    mainActivityFirstStoreProvider.overrideWithValue(InMemoryMainActivityFirstStore()),
    // #2414 — the device default depends on the screen and the role; the
    // suite was written against the bar, so a test that is about the
    // default overrides this or tests defaultNavigationStyle directly.
    navigationDefaultProvider.overrideWithValue(NavigationStyle.classic),
    // No-op realtime by default: the real impl touches Supabase.instance,
    // which does not exist under flutter_test (#413).
    ...realtimeSyncOverrides(realtime ?? FakeRealtimeSync()),
    appBadgeProvider.overrideWithValue(badge ?? FakeAppBadge()),
    // The clock is defaulted here rather than per-test so a screen that
    // starts reading it does not quietly re-arm the time bomb.
    clockProvider.overrideWithValue(clock ?? FixedClock(kTestNow)),
    realClockProvider.overrideWithValue(clock ?? FixedClock(kTestNow)),
    // #3659 — a pinned clock never reaches a midnight: no real timer.
    dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),

    authRepositoryProvider
        .overrideWithValue(auth ?? FakeAuthRepository.signedIn()),
    enabledFeatureKeysFromWorkspace, // #2495
    ...realtimeWiringFromApp, // #2495
    ...recorderTargetsFromApp, // #4158
    ...featureSheetsFromApp, // #2495
    workbookOriginRepositoryProvider.overrideWithValue(FakeWorkbookOriginRepository()),
    connectedInstallationsProvider.overrideWith((ref)=>connectedInstallations ?? FakeConnectedInstallations()),
      connectedSourcesProvider.overrideWith((ref) async=>connectedSources),
      // #1834 — no test reaches a real server's sign-in.
      identityConnectorProvider.overrideWithValue(
          identityConnector ?? const OfflineIdentityConnector()),
      // #2562 C2c — no enrolled host unless a test brings one.
      workspaceHostRepositoryProvider
          .overrideWithValue(workspaceHosts ?? const LocalOnlyWorkspaceHostRepository()),
      publicDiscoveryRepositoryProvider.overrideWith((ref)=>directoryFake),
      publicationRepositoryProvider.overrideWith((ref, _)=>directoryFake),
      directoryParticipantRepositoryProvider.overrideWith((ref)=>directoryFake),
      // #1823 — the account layer, in memory; the account is the session's.
      meRepositoryProvider.overrideWith((ref) => meFake),
      // nothing waits in another business unless a test says so
      myWaitingPortProvider.overrideWithValue(waiting ?? FakeMyWaiting()),
      // #2563 — the same fake answers leaving a space, on its host.
      workspaceAccessRepositoryProvider.overrideWith((ref) => meFake),
      linkedMeRepositoryProvider
          .overrideWith((ref) => linkedMe ?? FakeLinkedMeRepository()),
      // #4006 — the person's organisations, none unless a test gives some.
      organisationRepositoryProvider
          .overrideWith((ref) => organisations ?? FakeOrganisationRepository()),
      guestParticipationRepositoryProvider
          .overrideWithValue(guestVisits ?? FakeGuestParticipationRepository()),
      accountContactRepositoryProvider.overrideWith((ref,source)=>contacts??FakeAccountContactRepository()),
      personalMessageDirectoryRepositoryProvider.overrideWith((ref) =>
          personalDirectory ??
          (FakePersonalMessageDirectoryRepository(reachable: () => const [])
            ..refusal = const DirectoryRefused(DirectoryFailure.unsupported))),
      messengerRepositoryProvider.overrideWith(
          (ref, source) => messengers[source] ?? homeMessenger),
      captureProtectionProvider
          .overrideWithValue(capture ?? CaptureProtection.inert()),
      // #2559 C1 -- no app-switcher cover outside a native runner.
      switcherCoverProvider.overrideWithValue(SwitcherCover.inert()),
      accountActivityRepositoryProvider.overrideWithValue(accountActivity ?? FakeAccountActivityRepository()),
      invoiceGroupRepositoryProvider.overrideWithValue(invoiceGroups ?? FakeInvoiceGroupRepository()), // #3556
      financeHomeInstallationProvider.overrideWith((ref) async => homeInstallation),
      workspaceApplicationRepositoryProvider.overrideWithValue(applications ?? FakeWorkspaceApplicationRepository()),
      personalPreferencesRepositoryProvider.overrideWithValue(personalPreferences ?? FakePersonalPreferencesRepository()),
    identityBindingRepositoryProvider
        .overrideWithValue(identityBinding ?? FakeIdentityBindingRepository()),
    actionConfirmationRepositoryProvider
        .overrideWithValue(actionConfirmations ?? FakeActionConfirmationRepository()),
    oauthConsentRepositoryProvider.overrideWithValue(oauthConsent ??
        FakeOAuthConsentRepository(request: const OAuthConsentRequest(
          context: OAuthConsentContext(purpose: OAuthConsentPurpose.mcp,
              clientId: 'test-assistant', localUserId: 'test-user'),
        ))),
    mcpConnectionRepositoryProvider
        .overrideWithValue(mcpConnections ??
            FakeMcpConnectionRepository(installationId: kTestInstallationId)),
    mcpAdminRepositoryProvider.overrideWithValue(mcpAdmin ?? FakeMcpAdminRepository()),
    mcpOnboardingRepositoryProvider
        .overrideWithValue(mcpOnboarding ?? FakeMcpOnboardingRepository()),
    instanceRepositoryProvider.overrideWithValue(instance ?? FakeInstanceRepository()),
    stoppedOutsideRepositoryProvider.overrideWithValue(stoppedOutside ?? FakeStoppedOutside(now: DateTime.now)),
    businessMoveRepositoryProvider.overrideWithValue(businessMove ?? FakeBusinessMoveRepository()),
    // a test with several servers names the clients and the pool itself
    if (!severalMoveServers) oneMoveServer(),
    oldRecordsRepositoryProvider.overrideWithValue(oldRecords ?? FakeOldRecordsRepository()),
    activeMcpTargetProvider
        .overrideWith((ref) => fixedMcpTarget(ref, kTestInstallationId)),
    localSetupRepositoryProvider.overrideWithValue(localSetup ?? FakeLocalSetupRepository()),
    templateSearchRepositoryProvider.overrideWithValue(templateSearch ??
        FakeTemplateSearchRepository(source: () => workspaceRepo is FakeWorkspaceRepository ? workspaceRepo.templates : const [])),
    templateSharingRepositoryProvider.overrideWithValue(templateSharing ??
        FakeTemplateSharing(source: () => workspaceRepo is FakeWorkspaceRepository ? workspaceRepo.templates : const [])),
    secondFactorRepositoryProvider
        .overrideWithValue(secondFactor ?? FakeSecondFactorRepository()),
    workspaceRepositoryProvider.overrideWithValue(workspaceRepo),
    workspaceListRepositoryProvider.overrideWithValue(workspaceRepo), // #2564
    floorPlanRepositoryProvider.overrideWithValue(planRepo),
    // #2631 — rooms, parking areas and chargers, in memory.
    planResourceRepositoryProvider.overrideWithValue(FakePlanResourceRepository(
        planRepo is FakeFloorPlanRepository ? planRepo : FakeFloorPlanRepository())),
    chargingStationRepositoryProvider
        .overrideWithValue(chargingStations ?? FakeChargingStationRepository()),
    // #1923 C — saved Web-BI views, in memory.
    biViewRepositoryProvider
        .overrideWithValue(biViews ?? InMemoryBiViewRepository()),
    // #1924 — no server to sum invoices on unless a test brings one.
    financeKpiRepositoryProvider.overrideWithValue(
        financeKpis ?? const UnavailableFinanceKpiRepository()),
    // #3294 — nor to read the customer figures from.
    customerKpiRepositoryProvider.overrideWithValue(
        customerKpis ?? const UnavailableCustomerKpiRepository()),
    // #3294 step 2 — nor the vendor figures.
    vendorKpiRepositoryProvider.overrideWithValue(
        vendorKpis ?? const UnavailableVendorKpiRepository()),
    // #3294 step 3 — nor the sales figures.
    salesKpiRepositoryProvider.overrideWithValue(
        salesKpis ?? const UnavailableSalesKpiRepository()),
    // #3294 step 4 — nor the item figures.
    itemKpiRepositoryProvider.overrideWithValue(
        itemKpis ?? const UnavailableItemKpiRepository()),
    // Nor the figures over the projects.
    projectKpiRepositoryProvider.overrideWithValue(
        projectKpis ?? const UnavailableProjectKpiRepository()),
    // #988 — the deployment engine, in memory.
    deploymentRepositoryProvider
        .overrideWithValue(deployment ?? FakeDeploymentRepository()),
    accessoryRepositoryProvider
        .overrideWithValue(accessories ?? FakeAccessoryRepository()),
    reservationRepositoryProvider
        .overrideWithValue(reservations ?? FakeReservationRepository()),
    // #2185 — favourites and ratings in memory.
    placeFeedbackRepositoryProvider
        .overrideWithValue(placeFeedback ?? FakePlaceFeedbackRepository()),
    viesRepositoryProvider.overrideWithValue(FakeViesRepository()), // #2354
    companyLookupRepositoryProvider
        .overrideWithValue(FakeCompanyLookupRepository()), // #2863
    // #1855 — the booking-intent ledger and its scope: one fixed account
    // on one fixed server, so a test's intents never meet the device's.
    bookingIntentStoreProvider
        .overrideWithValue(bookingIntents ?? InMemoryBookingIntentStore()),
    bookingIntentScopeProvider.overrideWithValue(
      const BookingIntentScope(account: 'user-1', origin: 'https://test.local'),
    ),
    eventRepositoryProvider
        .overrideWithValue(events ?? FakeEventRepository()),
    calendarRepositoryProvider
        .overrideWithValue(calendar ?? FakeCalendarRepository()),
    ..._moneyOverrides(moneyRepo, creditMoves, invoiceActions, smallBusinessTurnover),
    settlementReviewsRepositoryProvider.overrideWithValue(
      settlementReviews ?? DemoSettlementReviews.empty(),
    ),
    // #3587 — the payments the invoicing home's "Received in" reads: the
    // Demo's reader over the same money fake (no server here otherwise).
    if (recordedPayments != null)
      recordedPaymentsRepositoryProvider.overrideWithValue(recordedPayments)
    else if (workspaceRepo is FakeWorkspaceRepository)
      recordedPaymentsRepositoryProvider.overrideWithValue(
        DemoRecordedPaymentsRepository(
          money: moneyRepo,
          workspaces: workspaceRepo,
        ),
      ),
    // #2590 — recording a month's usage is a command with no server here.
    usagePreparationProvider.overrideWithValue(
      usagePreparation ?? const FakeUsagePreparation(),
    ),
    creditRepositoryProvider
        .overrideWithValue(credits ?? FakeCreditRepository()),
    notificationServiceProvider
        .overrideWithValue(notifications ?? FakeNotificationService()),
    activeWorkspaceStoreProvider
        .overrideWithValue(activeWorkspace ?? InMemoryActiveWorkspaceStore()),
    // Camera scanner seam (K3): widget tests can't run a camera — the
    // fake renders a placeholder and lets tests emit codes on demand.
    qrScanWidgetBuilderProvider
        .overrideWithValue((qrScan ?? FakeQrScanner()).build),
    defaultWorkspaceStoreProvider
        .overrideWithValue(defaultWorkspace ?? InMemoryDefaultWorkspaceStore()),
    defaultLevelStoreProvider
        .overrideWithValue(defaultLevel ?? InMemoryDefaultLevelStore()),
    // The saved public pages live in memory, and the personal context is
    // the fake account at the test home: the real provider reads the
    // installation row through `Supabase.instance`.
    savedPlacesStoreProvider
        .overrideWithValue(savedPlaces ?? InMemorySavedPlacesStore()),
    discoveryViewStoreProvider
        .overrideWithValue(discoveryView ?? InMemoryDiscoveryViewStore()),
    // #3684 -- the places the map found: in memory, per test; and one
    // lookup at a time without the courtesy pause, so no timer outlives
    // a test that is not about the pacing.
    directoryLocationMemoryProvider
        .overrideWithValue(InMemoryDirectoryLocationMemory()),
    directoryLookupsProvider.overrideWith((ref) => DirectoryLookups(
          ref.watch(directoryGeocoderProvider),
          ref.watch(directoryLocationMemoryProvider),
          pause: Duration.zero,
        )),
    personalContextProvider.overrideWith((ref) async {
      final subject = await ref.watch(authStateProvider.future);
      if (subject == null) return null;
      return personal.PersonalContext(
        identity: personal.CanonicalIdentity(
          issuer: 'https://test.local/auth/v1',
          subject: subject,
        ),
        homeInstallationId: signedInAt,
        personalLocalUserId: subject,
        personalEpoch: 1,
      );
    }),
    // #2561 L4 -- the selected workspace's context, over the fake, and the
    // clients it registers its installation's client on.
    testContextClients(client: client),
    testWorkspaceContext(workspaceRepo, installationId: kTestInstallationId),
    // #586: the default booking period persists on-device.
    defaultPeriodStoreProvider
        .overrideWithValue(defaultPeriod ?? InMemoryDefaultPeriodStore()),
    updateSeenStoreProvider.overrideWith((ref, key) =>
        updateSeenStore?.call(key) ?? InMemoryUpdateSeenStore()),
    // #464: an in-memory read state — the prefs impl would need a
    // SharedPreferences mock in every widget test.
    noteSeenStoreProvider
        .overrideWithValue(noteSeen ?? InMemoryNoteSeenStore()),
    // #581: the bell filter persists on-device — in-memory for tests.
    notificationFilterStoreProvider.overrideWithValue(
        notificationFilters ?? InMemoryNotificationFilterStore()),
    // #606: dismissed help hints persist on-device — in-memory for tests.
    helpHintStoreProvider
        .overrideWithValue(helpHints ?? InMemoryHelpHintStore()),
    // #1173: the swipe-away shell flags persist on-device. The coach
    // mark defaults to SEEN so its pill never floats over a test that
    // is about something else — the tests that are about it pass their
    // own store.
    shellBarHiddenStoreProvider
        .overrideWithValue(shellBarHidden ?? InMemoryShellFlagStore()),
    shellSwipeCoachStoreProvider
        .overrideWithValue(shellSwipeCoach ?? InMemoryShellFlagStore(value: true)),
    // #3603 — the desk's sidebar or rail, per device: in memory per test.
    deskRailCollapsedStoreProvider
        .overrideWithValue(deskRailCollapsed ?? InMemoryShellFlagStore()),
    // #3607 — the record pane's width per list, in memory.
    paneWidthStoreProvider.overrideWithValue(InMemoryPaneWidthStore()),
    ..._profileOverrides(profile ?? FakeProfileRepository()),
    nfcUidReaderProvider.overrideWithValue(nfc ?? FakeNfcUidReader()),
    frontCameraStoreProvider
        .overrideWithValue(frontCamera ?? InMemoryFrontCameraStore()),
    pushAddressStoreProvider.overrideWithValue(InMemoryPushAddressStore()),
    // #780 — which Supabase instance the device talks to: in-memory in
    // tests, so no SharedPreferences channel and no real endpoint.
    backendSettingsStoreProvider
        .overrideWithValue(backendSettings ?? InMemoryBackendSettingsStore()),
    // #1650 — the resumable errand: in memory, so no test resumes another's.
    entryIntentStoreProvider
        .overrideWithValue(entryIntent ?? InMemoryEntryIntentStore()),
    // Where an account was last: in memory, so no test resumes another's.
    resumePlaceStoreProvider
        .overrideWithValue(resumePlaces ?? InMemoryResumePlaceStore()),
    // #3749 — my layout of Me › Home is read, never assumed: in memory, so
    // every test has a store that answers.
    spacePrefsStoreProvider
        .overrideWithValue(spacePrefs ?? InMemorySpacePrefsStore()),
    // #4621 — where a person who runs several businesses opens: in memory, per test.
    startPageStoreProvider.overrideWithValue(InMemoryStartPageStore()),
    // #1636 — the pending creation draft: in memory, per test.
    creationDraftStoreProvider
        .overrideWithValue(creationDraft ?? InMemoryCreationDraftStore()),
    // #1652 — the invitation kept across a server switch: in memory.
    pendingInvitationStoreProvider
        .overrideWithValue(pendingInvitation ?? InMemoryPendingInvitationStore()),
    // File cache would touch path_provider channels in tests — and boot
    // eviction runs on every app pump.
    cacheStoreProvider.overrideWithValue(InMemoryCacheStore()),
    // Share seam (0060): the real one opens a system share sheet.
    fileSharerProvider.overrideWithValue(
      fileSharer ??
          ({required bytes, required fileName, required mimeType, text}) async =>
              FileShareOutcome.sent,
    ),
    ...memberRolesFromFeatures, // #4690
    // nothing is joined unless a test says so
    recordJoiningsProvider.overrideWithValue(recordJoinings ?? DemoRecordJoinings(recordOf: (_, _) => null)),
    countryChoiceNoticeFromMoney, usualVatRatesFromMoney, setupStepValuesFromFeatures, // the coverage beside a country choice, a new business's rates
    ...takeOnFromApp,
    ...overviewTodayFromFeatures, // #4935
    ...attentionFromFeatures, // what needs you, from the features that own the work
    // #4690 step 3 -- the teachers' and suppliers' business links, none asked
    remoteLinkRepositoryProvider.overrideWithValue(remoteLinks ?? FakeRemoteLinks(now: () => DateTime.utc(2026, 12), available: false)),
    remoteOrderRepositoryProvider.overrideWithValue(remoteOrders ?? FakeRemoteOrders(now: () => DateTime.utc(2026, 12))),
    partyLinkRepositoryProvider.overrideWithValue(
      partyLinks ?? FakePartyLinkRepository(businesses: const {}, useCode: (_, _) => null),
    ),
  ];
}





/// Fake RFID/NFC reader: [available] toggles the tap path ([deviceStatus]
/// pins a precise state instead); [startFails] simulates a session that
/// will not start; [tap] drives a card presentation without hardware.
class FakeNfcUidReader extends NfcUidReader {
  FakeNfcUidReader({
    this.available = false,
    this.deviceStatus,
    this.startFails = false,
  });

  final bool available;
  final NfcStatus? deviceStatus;
  final bool startFails;
  ValueChanged<String>? _onUid;

  @override
  Future<NfcStatus> status() async =>
      deviceStatus ??
      (available ? NfcStatus.ready : NfcStatus.unsupported);

  @override
  Future<bool> startRead({required ValueChanged<String> onUid}) async {
    if (startFails) return false;
    _onUid = onUid;
    return true;
  }

  @override
  Future<void> stop() async => _onUid = null;

  /// Simulates a physical card tap with UID [uid] (already normalized).
  void tap(String uid) => _onUid?.call(uid);
}


/// Fake camera QR scanner (K3): [build] renders a keyed placeholder and
/// captures the sheet's onCode callback; [emit] simulates a decoded QR.
class FakeQrScanner {
  /// The lens the last build asked for (#773 surface defaults).
  bool? lastFront;

  ValueChanged<String>? _onCode;

  Widget build({required ValueChanged<String> onCode, bool front = true}) {
    lastFront = front;
    _onCode = onCode;
    return const ColoredBox(
      color: Color(0xFF222222),
      child: Center(child: Text('camera')),
    );
  }

  /// Simulates the camera decoding [code].
  void emit(String code) => _onCode?.call(code);
}


/// #1312 — a server whose `deskilo_schema_version()` answers [version];
/// null is a server that predates the marker.
/// #3726 — an installation floor fixed for a test: null is "no floor";
/// [unavailable] reads as silence.
class FixedAppFloorSource implements AppFloorSource {
  const FixedAppFloorSource(this.floor, {this.unavailable = false});
  final int? floor;
  final bool unavailable;
  @override
  Future<int?> read() async {
    if (unavailable) throw const AppFloorUnavailable('offline in the test');
    return floor;
  }
}

/// #3729 — one installation schema for every workspace, or one per
/// workspace id; [unavailable] throws as an offline host does. [floor] is
/// how the host's app floor judges this app (#3726).
class FixedInstallationSchemaSource implements InstallationSchemaSource {
  const FixedInstallationSchemaSource({
    this.number = requiredSchemaVersion,
    this.byWorkspace = const {},
    this.unavailable = false,
    this.installationId = 'test-installation',
    this.floor = AppFloorVerdict.accepted,
  });
  final int? number;
  final Map<String, int?> byWorkspace;
  final bool unavailable;
  final String installationId;
  final AppFloorVerdict floor;
  @override
  Future<InstallationAnswer> read(String workspaceId) async {
    if (unavailable) {
      throw InstallationSchemaUnavailable(
        'offline in the test',
        installationId: installationId,
      );
    }
    return (
      installationId: byWorkspace.containsKey(workspaceId)
          ? 'host-$workspaceId'
          : installationId,
      number: byWorkspace.containsKey(workspaceId)
          ? byWorkspace[workspaceId]
          : number,
      floor: floor,
    );
  }
}

class FixedSchemaVersionSource implements SchemaVersionSource {
  const FixedSchemaVersionSource(this.version, {this.unavailable = false});
  final int? version;
  final bool unavailable;
  @override
  Future<int?> read() async {
    if (unavailable) {
      throw const SchemaVersionUnavailable('offline in the test');
    }
    return version;
  }
}

/// #2564 — one fake serves my own row and the members' rows.
List<Override> _profileOverrides(ProfileRepository profile) => [
      profileRepositoryProvider.overrideWithValue(profile),
      memberProfileRepositoryProvider.overrideWithValue(profile),
    ];

/// #2591, #4569 — the Demo's money store serves each narrow port through its own adapter.
List<Override> _moneyOverrides(
  DemoMoney money,
  CreditMoveRepository? creditMoves,
  InvoiceActionCommands? invoiceActions,
  SmallBusinessTurnoverReader? smallBusinessTurnover,
) => [
      invoiceQueriesProvider.overrideWithValue(money.invoiceQueries),
      invoiceIssueDraftsProvider.overrideWithValue(ReadinessOnlyIssueDrafts(money.invoiceQueries)),
      memberAccountQueriesProvider.overrideWithValue(money.accountQueries),
      reportTemplateRepositoryProvider.overrideWithValue(money.reportTemplates),
      invoiceCommandsProvider.overrideWithValue(money.invoiceCommands),
      goodsWithCustomerPortProvider.overrideWithValue(const NoGoodsWithCustomer()),
      creditNoteGoodsPortProvider.overrideWithValue(const NoCreditNoteGoods()),
      invoiceActionCommandsProvider.overrideWithValue(invoiceActions ?? FakeInvoiceActionCommands(money)),
      taxReportingRepositoryProvider.overrideWithValue(money.taxReporting),
      commercialTermsProvider.overrideWithValue(money.commercialTerms),
      expenseRepositoryProvider.overrideWithValue(money.expenses),
      memberAccountCommandsProvider.overrideWithValue(money.accountCommands),
      chargeBillPortProvider.overrideWithValue(DemoChargeBills(money)),
      dunningRepositoryProvider.overrideWithValue(money.dunning),
      smallBusinessTurnoverReaderProvider.overrideWithValue(smallBusinessTurnover ?? DemoSmallBusinessTurnover.of(money)),
      billingRulesRepositoryProvider.overrideWithValue(money.billing),
      documentNumberingProvider.overrideWithValue(money.numbering),
      paymentGatewayRepositoryProvider.overrideWithValue(money.paymentGateway),
      eInvoiceTransmissionsProvider.overrideWithValue(money.eInvoices),
      // #3349 — the match dialog reads the moved credits.
      creditMoveRepositoryProvider.overrideWithValue(creditMoves ?? DemoCreditMoves(money)),
      accountingSourceQueriesProvider.overrideWithValue(money.accountingSource),
    ];

/// #3659 — under a pinned clock the business's day never ends: a day
/// boundary is never scheduled, so no real timer outlives a test. A test of
/// the midnight itself overrides `dayBoundarySchedulerProvider` with its own.
final class PinnedDayBoundaries implements DayBoundaryScheduler {
  const PinnedDayBoundaries();

  @override
  void Function() at(DateTime instant, void Function() fire) => () {};
}
