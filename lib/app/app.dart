// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/demo/demo_entry.dart';
import '../core/demo/demo_loader.dart';
import '../core/demo/presentation/demo_environment.dart';
import '../core/files/pdf_glyph_gap_notice.dart';
import '../core/l10n/app_language.dart';
import '../core/l10n/context_l10n.dart';
import '../core/looking_around/look_environment.dart';
import '../core/looking_around/look_providers.dart';
import '../core/motion/motion.dart';
import '../core/privacy/recording_banner.dart';
import '../core/shortcuts/bare_keys_switch.dart';
import '../core/shortcuts/shortcut_scope.dart';
import '../core/ui/adaptive/touch_sizes.dart';
import '../core/ui/app_scroll_behavior.dart';
import '../core/ui/kit/form_scroll.dart';
import '../core/ui/kit/page_title.dart';
import '../core/ui/system_insets_guard.dart';
import '../core/ui/view_focus_keeper.dart';
import '../features/profile/providers/personal_appearance_providers.dart';
import '../features/profile/providers/presence_providers.dart';
import '../features/task_recorder/presentation/recorder_gate.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/presentation/widgets/setup_return_bar.dart';
import '../features/workspace/providers/workspace_clock_providers.dart' show clockHeaderProvider;
import '../features/workspace/providers/workspace_providers.dart';
import '../l10n/app_localizations.dart';
import 'active_tax_reference.dart';
import 'boot_splash.dart';
import 'closed_page_notice.dart';
import 'design_fallback_notice.dart';
import 'notification_tap_routing.dart';
import 'open_pages.dart';
import 'page_frame.dart';
import 'page_waits.dart';
import 'route_classes.dart';
import 'routed_builder.dart';
import 'router.dart';
import 'search_wiring.dart';
import 'shell/desk_frame.dart';
import 'shell/desk_scaffold.dart';
import 'shell/layer_chrome.dart';
import 'shell/window_title.dart';
import 'switcher_cover_host.dart';
import 'theme.dart';
import 'timing_reporting_wiring.dart';

/// The composition root: the real app, or the demonstration space
/// wrapped around it (#1379).
///
/// The demo is not a different app and has no screens of its own. It is
/// the same [DeskiloApp], built inside a container whose repositories are
/// the fixture's — so the router, the shell and every screen below are
/// the ones a member uses, reading synthetic data.
class DeskiloRoot extends ConsumerWidget {
  const DeskiloRoot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(demoEntryProvider)) return const DemoGate(child: DeskiloApp());
    // a visitor to the made-up businesses of the server: the same app on a visitor's client
    return ref.watch(lookVisitProvider.select((visit) => visit != null)) ? const LookGate(child: DeskiloApp()) : const DeskiloApp();
  }
}

/// Composition root of DesKilo.
class DeskiloApp extends ConsumerWidget {
  const DeskiloApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    // Fire-and-forget last-seen heartbeat (#223): runs while signed in
    // and foregrounded, pauses otherwise. Failures only hit the trace.
    ref
      ..watch(presenceBootstrapProvider)
      ..watch(clockHeaderProvider) // here, as Me has a shell of its own and writes to test businesses too
      // #2478 — the VAT functions run on the installation's reference data.
      ..watch(activeTaxReferenceProvider)
      // #2559 C2 — a tapped notification opens only what it may.
      ..watch(notificationTapRoutingProvider)
      // Recordings past their time go once after the start. Listened to, not
      // watched: its answer changes nothing on the screen.
      ..listen(recordingsCleanedProvider, (_, _) {})
      ..watch(diagnosticsReportingProvider); // #4416 errors, #4731 form timings: as the person and business allow
    // Motion pass (#611): the `uiAnimations` flag decides route
    // transitions (baked into the theme) and, via [MotionSettings] in
    // the builder, every in-app animation. Watching the feature set here
    // makes a flag flip rebuild the whole MaterialApp — hot toggle, no
    // restart (the Features screen invalidates the providers).
    final animations = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.uiAnimations);
    // #1289 — the workspace's brand seed, when it chose one and the flag
    // is on; null derives the product's own palette, pixel for pixel.
    final seed = ref.watch(workspaceBrandSeedProvider);
    final brand = seed == null ? null : Color(seed);
    // The app is built in a language that is in memory: on the web every one
    // but English is fetched first.
    return AppLanguage(
      // null keeps the standard system-locale resolution (#147).
      chosen: ref.watch(personalLocaleProvider),
      builder: (context, locale) => MaterialApp.router(
      onGenerateTitle: (context) =>
          context.l10n.appTitle,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      scrollBehavior: const AppScrollBehavior(),
      locale: locale,
      theme: DeskiloTheme.light(animations: animations, brand: brand),
      darkTheme: DeskiloTheme.dark(animations: animations, brand: brand),
      // null follows the system brightness (#160).
      themeMode:
          ref.watch(personalThemeProvider) ?? ThemeMode.system,
      // Boot splash (field request): covers every route until the data
      // warm-up finishes — the user never watches the form assemble.
      // MotionSettings sits above the navigator so every screen, sheet
      // and snackbar reads the uiAnimations flag from one place (#611).
      // #917 — the development strip sits ABOVE the navigator, so it
      // shows on every route there is, and above the splash, so it is
      // there from the first frame the workspace is known.
      // #970 — the demo blur sits above everything, banner included.
      builder: (context, child) => TouchSizes(child: MotionSettings(
        animationsEnabled: animations,
        // #1379 — the demonstration bar renders INSIDE the app, where a
        // theme and five languages exist. In live mode there is no
        // DemoEnvironment above it and it returns its child untouched.
        // #1514 — and the filming strip below it, for the same reason:
        // above the navigator so it is on every route there is, and
        // permanent, so nobody records for ten minutes believing the
        // mode was on — or works for a day on invented names believing
        // they were real.
        // #1823 — the layer on top decides the chrome: Me wears DesKilo's
        // ink-blue and no strip; a space wears its brand and, when it is
        // one, the #917 development strip. A visit to a made-up business has its slim line.
        child: DemoControls(child: LookControls(
          // #1865 — where the recorder's live layer comes over the app.
          // Out of the start-up path: it renders its child alone until the
          // recorder is opened or a guide starts in this run, and keeps
          // nobody waiting while the layer is fetched.
          child: RecorderFrame(
            router: router,
            child: RecordingBanner(
            // #2559 C1 -- tells the native app-switcher cover which frame
            // is on screen; renders LayerChrome untouched.
            child: SwitcherCoverHost(
            router: router,
            child: LayerChrome(
              router: router,
              animations: animations,
              child: ClosedPageNoticeHost(router: router, child: PdfGlyphGapNoticeHost(router: router, child: DesignFallbackNoticeHost(router: router, child: BootSplash(child: SystemInsetsGuard(child: RoutedBuilder(
                router: router,
                builder: (context, path) => Consumer(
                  builder: (context, ref, _) {
                    // #3603 — on the desk the window is the desk's, drawn
                    // around the navigator; its page area takes the column
                    // (desk_frame.dart).
                    final desk = deskShownAt(
                      context,
                      path,
                      inBusiness:
                          ref.watch(currentWorkspaceProvider).value != null,
                    );
                    // #2869 — the way back to the setup guide.
                    // The keyboard stays in what lies in front of it.
                    final page = ViewFocusKeeper(child: PageWaitsHost(path: path, child: _withBars(router, child)));
                    // #3610 — the app's keys and search, in a business
                    // page while search and keys are on.
                    final keys =
                        ref.watch(currentWorkspaceProvider).value != null &&
                        chromeOf(path) == RouteChrome.desk &&
                        ref
                            .watch(enabledFeaturesSyncProvider)
                            .contains(WorkspaceFeature.quickSearch);
                    BuildContext? navigator() =>
                        router.routerDelegate.navigatorKey.currentContext;
                    // #3605 — the window's title, on the desk and off it.
                    // #3789 — the top page's own name, for the crumbs
                    // and the window title.
                    return ShortcutHost(
                      enabled: keys,
                      bareKeys: bareKeysOn(ref), // #4921 — this device's switch
                      dialogContext: navigator,
                      onSearch: () {
                        final at = navigator();
                        if (at == null) return;
                        unawaited(openSearch(at, router, later: navigator, appRef: ref));
                      },
                      child: PageNameScope(
                      path: path,
                      child: WindowTitle(
                      router: router,
                      path: path,
                      child: desk
                          ? DeskFrame(router: router, path: path, child: page)
                          // #3604 — the measure its route declares.
                          : _offDesk(path, page),
                    ),
                    ),
                    );
                  },
                ),
              )))))),
            ),
            ),
          ),
          ),
        ))),
      ),
      routerConfig: ref.watch(appRouterConfigProvider),
      ),
    );
  }
}

/// The open page with what may stand around it: the line about a language that
/// could not be fetched, and the way back to the setup guide.
Widget _withBars(GoRouter router, Widget? child) => SetupReturnBar(
  router: router,
  child: LanguageNotice(child: child ?? const SizedBox.shrink()),
);

/// #3604 — off the desk, [page] in the measure its route declares; #4034 —
/// walked by Tab as the desk's page area is ([PageTraversalPolicy]).
Widget _offDesk(String path, Widget page) => FocusTraversalGroup(
  policy: PageTraversalPolicy(),
  child: framePage(path, page, inside: false),
);
