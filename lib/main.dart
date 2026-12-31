// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'app/app_initializer.dart';
import 'app/bootstrap.dart';
import 'app/front_door.dart';
import 'app/opening_route.dart';
import 'app/whole_app_gate.dart';
import 'core/demo/demo_reload_marker.dart';
import 'core/demo/demo_reload_storage.dart';
import 'core/files/file_saver.dart';
import 'core/l10n/app_language.dart' show fetchFirstLanguage;
import 'core/locale/locale_controller.dart' show languageChosenHere;
import 'core/navigation/view_focus_after_frame.dart';
import 'core/notifications/browser_notification_service.dart';
import 'core/notifications/deferred_notification_service.dart';
import 'core/notifications/local_notification_service.dart';
import 'core/notifications/notification_taps.dart';
import 'core/trace/trace_hooks.dart';
import 'core/trace/trace_logger.dart';
import 'core/ui/failed_part_tile.dart';

Future<void> main() async {
  installViewFocusAfterFrame(WidgetsFlutterBinding.ensureInitialized());
  // Always-on error trace (#144): file-backed logger plus global hooks for
  // framework and platform errors. Installed first so even boot failures
  // below land in the trace.
  final trace = TraceLogger.instance = createAppTraceLogger();
  installGlobalTraceHooks(trace);
  // #4416 — a part that fails to build says so in words in a release build.
  installFailedPartTile();
  // #992 — a row whose system columns break the server's invariants is
  // reported to the trace, never trusted silently.
  SystemColumns.onBreach = (detail) => trace.warn('data', detail);

  // Everywhere but on the web the whole app is part of the binary: what it
  // needs first is prepared beside the start-up below.
  if (!kIsWeb) unawaited(loadWholeApp());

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
    await (loadWholeApp(), language).wait;
    runApp(serverChoice(chosen.complete));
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
  void openWholeApp(Uri? address) => runApp(KeyedSubtree(
    key: const ValueKey('whole-app'),
    child: wholeApp((notifications: notifications, taps: taps, address: address)),
  ));
  // #5830 — on the web the sign-in opens without the rest of the app, which is
  // fetched behind it. For whoever is signed in, and for every page but the
  // sign-in, the whole app is fetched first; the page says how far it is and
  // when it does not come (web/boot_status.js), and so does the front door
  // once [aPageIsShown].
  Future<void> startApp({bool aPageIsShown = false}) async {
    final asked = platformOpeningRoute();
    final signIn = kIsWeb &&
        opensOnSignIn(
          asked,
          page: Uri.base,
          signedIn: Supabase.instance.client.auth.currentSession != null,
          inDemo: needsDemoReloadEntry(createDemoReloadMarker()?.read() ?? DemoReloadMarkerState.absent, asked),
        );
    if (signIn || (kIsWeb && aPageIsShown)) {
      return runApp(FrontDoor(asked: asked, signIn: signIn, open: openWholeApp));
    }
    try {
      await loadWholeApp();
    } on Object catch (e, st) {
      return trace.error('boot', 'the app could not be fetched', error: e, stackTrace: st);
    }
    openWholeApp(null);
  }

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
        unawaited(startApp(aPageIsShown: true));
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
