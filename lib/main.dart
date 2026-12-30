// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/app_initializer.dart';
import 'app/attention_wiring.dart';
import 'app/board_install_wiring.dart';
import 'app/bootstrap.dart';
import 'app/business_day_wiring.dart';
import 'app/business_icon_wiring.dart';
import 'app/client_record_disposal_wiring.dart';
import 'app/country_coverage_wiring.dart';
import 'app/employment_wiring.dart';
import 'app/feature_sheets_wiring.dart';
import 'app/finance_hosts_wiring.dart';
import 'app/me_money_wiring.dart';
import 'app/member_roles_wiring.dart';
import 'app/overview_today_wiring.dart';
import 'app/private_values_wiring.dart';
import 'app/realtime_invalidations.dart';
import 'app/recorder_target_wiring.dart';
import 'app/refusals_wiring.dart';
import 'app/same_person_wiring.dart';
import 'app/server_choice_app.dart';
import 'app/session_wiring.dart';
import 'app/setup_step_values_wiring.dart';
import 'app/space_rental/place_rate_card.dart' show openPlaceRateCardFromApp;
import 'app/space_rental/rentable_places.dart' show planPlacesFromApp, rentOutPlacesFromApp;
import 'app/space_rental/rented_rooms_way.dart' show openRentedRoomsFromApp;
import 'app/space_rental/room_rate_card.dart' show openRoomRateCardFromApp;
import 'app/system_date_wiring.dart';
import 'app/take_on_wiring.dart';
import 'app/till_wiring.dart';
import 'app/time_drafts_wiring.dart';
import 'app/whatsapp_groups_wiring.dart';
import 'core/cache/read_retry.dart';
import 'core/files/file_saver.dart';
import 'core/instance/tax_reference_bundle_asset.dart';
import 'core/l10n/app_language.dart' show fetchFirstLanguage;
import 'core/locale/locale_controller.dart' show languageChosenHere;
import 'core/navigation/view_focus_after_frame.dart';
import 'core/notifications/browser_notification_service.dart';
import 'core/notifications/deferred_notification_service.dart';
import 'core/notifications/local_notification_service.dart';
import 'core/notifications/notification_providers.dart';
import 'core/notifications/notification_taps.dart';
import 'core/trace/timings/timing_hooks.dart' show TimingProviderObserver;
import 'core/trace/trace_hooks.dart';
import 'core/trace/trace_logger.dart';
import 'core/trace/trace_provider_observer.dart';
import 'core/ui/failed_part_tile.dart';
import 'features/auth/providers/auth_providers.dart';
import 'features/me/providers/me_providers.dart'
    show myReservationsSourcesFromMe, mySessionsFromMe, pendingAdmissionsFromMe;
import 'features/money/providers/expense_schedule_providers.dart'
    show eventSourceOpenersFromMoney;
import 'features/profile/providers/profile_providers.dart';
import 'features/reservations/providers/reservation_providers.dart'
    show audienceMembersFromReservations;
import 'features/workspace/providers/settings_providers.dart';
import 'features/workspace/providers/task_context_wiring.dart';
import 'features/workspace/providers/workspace_providers.dart';
import 'features/workspace/providers/workspace_roles_providers.dart';

Future<void> main() async {
  installViewFocusAfterFrame(WidgetsFlutterBinding.ensureInitialized());
  // #2478 — the VAT functions answer from the bundled reference data until
  // the installation's own rows replace it. #3102 — parsed off the UI
  // isolate while the start-up below runs; awaited before the first screen.
  final taxReference = installBundledTaxReference();

  // Always-on error trace (#144): file-backed logger plus global hooks for
  // framework and platform errors. Installed first so even boot failures
  // below land in the trace.
  final trace = TraceLogger.instance = createAppTraceLogger();
  installGlobalTraceHooks(trace);
  // #4416 — a part that fails to build says so in words in a release build.
  installFailedPartTile();
  // #4413 — each feature's refusal codes and their words.
  registerFeatureRefusals();
  // #992 — a row whose system columns break the server's invariants is
  // reported to the trace, never trusted silently.
  SystemColumns.onBreach = (detail) => trace.warn('data', detail);

  // On the web every language but English is fetched. The person's one is
  // fetched beside the start-up below and awaited with it, so the first page
  // is already in it.
  final language = languageChosenHere().then(fetchFirstLanguage);

  // #2343 — a build without a default server (F-Droid) asks which server
  // to use before anything is contacted. The choice is stored, and the
  // essential start-up below runs on it: no restart.
  if (await needsServerChoice().catchError((Object e, StackTrace st) {
    trace.error('boot', 'stored server unreadable', error: e, stackTrace: st);
    return false;
  })) {
    final chosen = Completer<void>();
    await (taxReference, language).wait;
    runApp(ProviderScope(
      overrides: [
        enabledFeaturesSyncProvider
            .overrideWithValue(ServerChoiceApp.features),
        enabledFeatureKeysFromWorkspace, // #2495
      ],
      child: ServerChoiceApp(onChosen: chosen.complete),
    ));
    await chosen.future;
  }

  // Defensive boot (#86, #2015): the essential start-up runs ONCE, with a
  // deadline. A failure or a hang shows a truthful recovery screen instead
  // of an app whose providers would touch an uninitialised Supabase client;
  // a late success hands over to the real app. Failures land in the trace.
  final boot = EssentialBoot(initializeApp().catchError((Object e, StackTrace st) {
    debugPrint('Supabase initialization failed: $e\n$st');
    trace.error('boot', 'Supabase initialization failed',
        error: e, stackTrace: st);
    Error.throwWithStackTrace(e, st);
  }));
  // One-time repair (Downloads pass): exports saved by older builds sit
  // in the hidden app dir — move them into the visible Downloads. Fire
  // and forget; failures land in the trace, never block boot.
  unawaited(migrateLegacyExports().then((moved) {
    if (moved > 0) trace.warn('files', 'migrated $moved legacy exports');
  }).catchError((Object e, StackTrace st) {
    trace.error('files', 'legacy export migration failed',
        error: e, stackTrace: st);
  }));

  // #2015 — local notifications never hold the first frame: the app gets
  // the deferred service now, the platform one attaches when it is ready
  // (#86: a failed init leaves the honest no-op behaviour).
  final notifications = DeferredNotificationService();
  // #2559 C2 — the taps inbox exists before the platform service, so the
  // tap that launched the app waits for the router instead of being lost.
  final taps = NotificationTaps();
  _attachNotifications(notifications, taps, trace);
  void startApp() => runApp(
    ProviderScope(
      // #742 — every provider failure lands in the trace.
      observers: const [TraceProviderObserver(), TimingProviderObserver()], // #4731 a provider's time, while measured
      // #3103 — no tenfold retry of a denial; two quick ones for a blip.
      retry: readRetry,
      overrides: [
        notificationServiceProvider.overrideWithValue(notifications),
        notificationTapsProvider.overrideWithValue(taps),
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
        tillCustomersFromApp, counterCustomerRequiredFromApp, // #4583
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
      ],
      child: const DeskiloRoot(),
    ),
  );
  await taxReference;
  final state = await boot.settle(Future<void>.delayed(kEssentialBootDeadline));
  await language;
  if (state == BootState.ready) return startApp();
  trace.warn('boot', 'essential start-up ${state.name}: recovery screen shown');
  var started = false;
  // A ProviderScope of its own (riverpod_lint): the recovery screen reads
  // no provider, and the real app gets its full scope in startApp().
  runApp(ProviderScope(
    child: BootRecoveryApp(
      boot: boot,
      onReady: () {
        if (started) return;
        started = true;
        trace.log(TraceLevel.info, 'boot', 'essential start-up completed late');
        startApp();
      },
    ),
  ));
}

/// Gives the app the notifications this platform has, when they are ready.
void _attachNotifications(DeferredNotificationService notifications, NotificationTaps taps, TraceLogger trace) {
  // #614: the web has no local-notification scheduling (zonedSchedule
  // and the pending mirror both throw) — said once instead of erroring on
  // every sweep. The browser's service only knows whether it is allowed.
  if (kIsWeb) {
    unawaited(notifications.attach(const BrowserNotificationService()));
    trace.log(TraceLevel.info, 'notifications', 'web build — local notifications disabled');
  } else {
    unawaited(LocalNotificationService.initialize(taps: taps).then(
      notifications.attach,
      onError: (Object e, StackTrace st) {
        debugPrint('Notification initialization failed: $e\n$st');
        trace.error('boot', 'Notification initialization failed',
            error: e, stackTrace: st);
      },
    ));
  }
}
