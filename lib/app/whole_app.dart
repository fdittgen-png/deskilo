// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5830 -- the whole app: everything it is wired from, and every page. On the web this is a separate download
// (whole_app_gate.dart, its only importer): the sign-in is shown without it (front_door.dart).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/cache/read_retry.dart';
import '../core/instance/tax_reference_bundle_asset.dart';
import '../core/notifications/notification_providers.dart';
import '../core/notifications/notification_taps.dart';
import '../core/realtime/old_reads.dart';
import '../core/time/clock.dart' show SystemClock;
import '../core/trace/timings/timing_hooks.dart' show TimingProviderObserver;
import '../core/trace/trace_provider_observer.dart';
import '../features/auth/providers/auth_providers.dart';
import '../features/me/providers/me_providers.dart'
    show myReservationsSourcesFromMe, mySessionsFromMe, pendingAdmissionsFromMe;
import '../features/money/providers/expense_schedule_providers.dart'
    show eventSourceOpenersFromMoney;
import '../features/profile/providers/profile_providers.dart';
import '../features/reservations/providers/reservation_providers.dart'
    show audienceMembersFromReservations;
import '../features/workspace/providers/settings_providers.dart';
import '../features/workspace/providers/task_context_wiring.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../features/workspace/providers/workspace_roles_providers.dart';
import 'app.dart';
import 'app_seams.dart';
import 'attention_wiring.dart';
import 'board_install_wiring.dart';
import 'business_day_wiring.dart';
import 'business_icon_wiring.dart';
import 'client_record_disposal_wiring.dart';
import 'country_coverage_wiring.dart';
import 'employment_wiring.dart';
import 'feature_sheets_wiring.dart';
import 'finance_hosts_wiring.dart';
import 'me_money_wiring.dart';
import 'member_roles_wiring.dart';
import 'opening_route.dart';
import 'overview_today_wiring.dart';
import 'private_values_wiring.dart';
import 'realtime_invalidations.dart';
import 'recorder_target_wiring.dart';
import 'refusals_wiring.dart';
import 'same_person_wiring.dart';
import 'server_choice_app.dart';
import 'session_wiring.dart';
import 'setup_step_values_wiring.dart';
import 'space_rental/place_rate_card.dart' show openPlaceRateCardFromApp;
import 'space_rental/rentable_places.dart' show planPlacesFromApp, rentOutPlacesFromApp;
import 'space_rental/rented_rooms_way.dart' show openRentedRoomsFromApp;
import 'space_rental/room_rate_card.dart' show openRoomRateCardFromApp;
import 'system_date_wiring.dart';
import 'take_on_wiring.dart';
import 'till_wiring.dart';
import 'time_drafts_wiring.dart';
import 'whatsapp_groups_wiring.dart';
import 'whole_app_start.dart';

/// What the app needs before its first page.
Future<void> prepareWholeApp() async {
  // #2478 — the VAT functions answer from the bundled reference data until
  // the installation's own rows replace it. #3102 — parsed off the UI
  // isolate while the start-up runs; awaited before the first screen.
  final taxReference = installBundledTaxReference();
  // #4413 — each feature's refusal codes and their words.
  registerFeatureRefusals();
  await taxReference;
}

/// #5851 -- how long ago each list was read that no live update reports on.
final _ages = ReadAges(clock: const SystemClock(), reads: readsWithoutFeed, steady: steadyReads);

/// What each part of the app gets from another one, in every scope the app runs in.
final List<Override> _seams = [
  sessionSourceFromAuth, // #2495
  captureReaderNameFromProfile, // #2495
  enabledFeatureKeysFromWorkspace, // #2495
  taskContextFromWorkspace, // #3608
  activeSettingsFromWorkspace, // #2486
  platformSettingsFromWorkspace, // #2553
  audienceRolesFromWorkspace, // #2575
  audienceMembersFromReservations, // #2575
  myReservationsSourcesFromMe, ...mySessionsFromMe, // #2553, #3634
  pendingAdmissionsFromMe, // #3696
  financeHostsFromMe, ...memberRolesFromFeatures, ...overviewTodayFromFeatures, ...attentionFromFeatures, waitingFiguresFromServer, attentionAfterThePage, countryChoiceNoticeFromMoney, usualVatRatesFromMoney, setupStepValuesFromFeatures, // #2557, #4690, #4935; the coverage beside a country choice
  ...takeOnFromApp, // what of a file a person may bring, and its records
  financeHomeFromMe, ...meMoneyFromApp, // #3556; the open invoices of a business and ending an access, for Me
  financeWorkspaceEntryFromApp, // #3556 1b
  financeBilledEntryFromApp, // #4165
  samePersonFromApp,
  businessWorkspacesFromApp, // #4167
  tillPortFromApp, // #4366
  tillDrawerPortFromApp, tseConnectionPortFromApp, dsfinvkPortFromApp, tillJournalPortFromApp, tillCommissioningPortFromApp, // #4367, #4369, #4371, #4932
  tillSessionsFromApp, tillBillsOfferedFromApp, // #4367
  tillTagReaderFromApp, tillSellingPlaceFromApp, tillPassKeysFromApp, tillPassesOfferedFromApp, cashReasonsEditableFromApp, cashReasonAccountsEditableFromApp, cashReasonIssuersFromApp, serviceRoomKindsFromApp, serviceActivityBusinessFromApp, sessionActivityStartFromApp, serviceActivityRoomsFromApp, serviceActivityPeopleFromApp, classFilterNamesFromApp, biTeacherNamesFromApp, serviceDepositsFromApp, placeClassSpansFromApp, rosterOutboxOwnerFromApp, planClassInRoomFromApp, openRoomRateCardFromApp, openPlaceRateCardFromApp, openRentedRoomsFromApp, rentOutPlacesFromApp, planPlacesFromApp, // #4578, #4473, #4629, #4690, #5254
  drawerSettingsFromApp, // #4367
  tillOfflinePortFromApp, // #4373
  tillOfflineStoreFromApp, // #4373
  timeDraftStoreFromApp,
  tillOfflineEnabledFromApp, tillOfflineDeciderFromApp, // #4373, #4962
  counterDocumentChannelFromApp, // #4184
  tillCustomersFromApp, counterCustomerRequiredFromApp, counterMealVouchersFromApp, // #4583
  counterSettingsEditorFromApp, // #4184
  counterBookPortFromApp, counterHangingPortFromApp, tillInvoicePaymentFromApp, tillSecondPersonFromApp, // #4185, #4970
  tillLayoutPortFromApp, tillBoardPortFromApp, deviceScopeFromApp, tillLayoutsOnFromApp, mayLayOutTillsFromApp, tillPrinterOnFromApp, tillBusinessFromApp, usbLinkHostFromApp, boardInstallTargetFromApp, boardInstallerFromApp, // #4448, #4368, #4906, #4466
  businessDayFromApp, // #4426
  ...systemDateFromApp,
  businessIconFromApp,
  privateValuesFromAccount, // #2552
  eventSourceOpenersFromMoney, // #2573
  ...realtimeWiringFromApp, // #2495
  ...recorderTargetsFromApp, employmentFromApp, whatsappGroupsFromApp, whatsappAudienceChoicesFromApp, whatsappGroupsListFromApp, conversationWhatsappFromApp, classWhatsappFromApp, // #4158
  ...featureSheetsFromApp, clientRecordsFromApp, clientRecordDisposalFromApp, clientRecordHoldsFromApp, // #2495, #4182
];

/// Shows the app in its scope, in place of what stood before it: a scope of its own, never the one before it with other
/// overrides.
void openWholeApp(AppStart start) => runApp(
  ProviderScope(
    key: const ValueKey('whole-app'),
    // #742 — every provider failure lands in the trace.
    observers: [const TraceProviderObserver(), const TimingProviderObserver(), _ages], // #4731 a provider's time, while measured
    // #3103 — no tenfold retry of a denial; two quick ones for a blip.
    retry: readRetry,
    overrides: [
      notificationServiceProvider.overrideWithValue(start.notifications),
      notificationTapsProvider.overrideWithValue(start.taps),
      handedOverRouteProvider.overrideWithValue(start.address),
      readAgesProvider.overrideWithValue(_ages), // #5851
      ..._seams, appSeamsProvider.overrideWithValue(_seams),
    ],
    child: const DeskiloRoot(),
  ),
);

/// #2343 — asks which server to use, before there is one.
void openServerChoice(VoidCallback onChosen) => runApp(
  ProviderScope(
    overrides: [
      enabledFeaturesSyncProvider.overrideWithValue(ServerChoiceApp.features),
      enabledFeatureKeysFromWorkspace, // #2495
    ],
    child: ServerChoiceApp(onChosen: onChosen),
  ),
);
