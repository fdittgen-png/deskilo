// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5830 -- the sign-in in front of the app. On the web the whole app is a separate download (whole_app_gate.dart), and
// somebody who is not signed in needs only this page of it: it opens first, and the rest is fetched behind it. When the
// person has signed in, or goes to another page, the whole app takes this one's place at that address.
//
// It is the app's own sign-in screen with the app's theme and language, over the few providers it reads. What the person
// came for is kept on the device as the whole app keeps it (entry_intents.dart), so a reload on the way loses nothing.
//
// test/app/front_door_test.dart holds that no other part of the app is reached from here.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';

import '../core/browser/part_progress.dart';
import '../core/cache/read_retry.dart';
import '../core/l10n/app_language.dart';
import '../core/l10n/context_l10n.dart';
import '../core/locale/locale_controller.dart';
import '../core/navigation/routes.dart' show kHomeAddress;
import '../core/theme/theme_controller.dart';
import '../core/trace/trace_logger.dart';
import '../core/trace/trace_provider_observer.dart';
import '../core/ui/app_scroll_behavior.dart';
import '../core/ui/deferred_gate.dart';
import '../core/ui/view_focus_keeper.dart';
import '../features/auth/presentation/screens/auth_screen.dart';
import '../features/auth/providers/auth_providers.dart';
import '../l10n/app_localizations.dart';
import 'entry_intent.dart';
import 'entry_intents.dart';
import 'route_classes.dart';
import 'theme.dart';
import 'whole_app_gate.dart';

/// What a sign-in that comes back from somewhere else adds to the page's address.
const _signInReturns = {'code', 'error', 'access_token', 'refresh_token', 'token_hash', 'deskilo_flow'};

/// Whether the sign-in is all that somebody needs who opens the app at [address], in the browser's page [page]: nobody
/// is [signedIn], no sign-in comes back, no visit to the Demo goes on ([inDemo]), and the address is the bare one, the
/// sign-in's own, or a page that asks to sign in and that a person can be brought back to. Every other address is for
/// the whole app to read.
bool opensOnSignIn(Uri address, {required Uri page, required bool signedIn, required bool inDemo}) {
  if (signedIn || inDemo || page.queryParameters.keys.any(_signInReturns.contains)) return false;
  if (const {'', '/', '/auth'}.contains(address.path)) return !address.hasQuery && !address.hasAuthority;
  return EntryIntent.validatedLocation('$address') != null &&
      const {RouteClass.nativeAccount, RouteClass.workspace}.contains(classifyRoute(address.path));
}

/// The sign-in, until the whole app is needed.
class FrontDoor extends StatelessWidget {
  const FrontDoor({required this.asked, required this.open, this.signIn = true, this.overrides = const [], super.key});

  /// The address the app was opened with.
  final Uri asked;

  /// Puts the whole app in this one's place, at an address.
  final ValueChanged<Uri> open;

  /// Whether the sign-in opens first; else the way to the whole app does.
  final bool signIn;

  /// What a test puts in place of the server and the device.
  @visibleForTesting
  final List<Override> overrides;

  @override
  Widget build(BuildContext context) => ProviderScope(
    observers: const [TraceProviderObserver()],
    retry: readRetry,
    overrides: [sessionSourceFromAuth, ...overrides],
    child: _FrontDoorApp(asked: asked, signIn: signIn, open: open),
  );
}

class _FrontDoorApp extends ConsumerStatefulWidget {
  const _FrontDoorApp({required this.asked, required this.signIn, required this.open});

  final Uri asked;
  final bool signIn;
  final ValueChanged<Uri> open;

  @override
  ConsumerState<_FrontDoorApp> createState() => _FrontDoorAppState();
}

class _FrontDoorAppState extends ConsumerState<_FrontDoorApp> {
  late final GoRouter _router = GoRouter(
    initialLocation: widget.signIn ? '/auth' : _address,
    overridePlatformDefaultLocation: true,
    routes: [
      GoRoute(
        path: '/auth',
        // The older link to the Demo (`/auth?demo=1`) is for the whole app.
        builder: (context, state) =>
            state.uri.hasQuery ? _opening(state) : const AuthScreen(demoEntry: _DemoOffer()),
      ),
      GoRoute(path: '/:rest(.*)', builder: (context, state) => _opening(state)),
    ],
  );

  /// The address the app was opened with, as the router takes it.
  String get _address => widget.asked.path.isEmpty ? kHomeAddress : '${widget.asked}';

  Widget _opening(GoRouterState state) => _Opening(address: state.uri, open: widget.open);

  @override
  void initState() {
    super.initState();
    _keepWhatWasAsked();
    partArrived.addListener(_hears);
    // Behind the first page, while the person signs in. A fetch that fails here is asked for again when the app is needed,
    // and then says so.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        ref.read(wholeAppLoaderProvider)().catchError((Object e, StackTrace st) {
          TraceLogger.instance.warn('boot', 'the app was not fetched behind the sign-in', error: e, stackTrace: st);
        }),
      );
    });
  }

  @override
  void dispose() {
    partArrived.removeListener(_hears);
    _router.dispose();
    super.dispose();
  }

  /// The page tells the share of what is on its way only from the moment somebody listens.
  void _hears() {}

  /// The page the person came for waits on the device until they have signed in.
  void _keepWhatWasAsked() {
    final location = EntryIntent.validatedLocation('${widget.asked}');
    final intents = ref.read(entryIntentsProvider.notifier);
    if (location == null) return;
    unawaited(Future.microtask(() => intents.capture(EntryIntent.openValidated(intents.nextId(), location))));
  }

  /// The person is signed in: on to the page they came for, in the sign-in's place in the browser's history.
  void _goOn() {
    final context = _router.routerDelegate.navigatorKey.currentContext;
    final to = ref.read(entryIntentsProvider)?.destination ?? kHomeAddress;
    if (context == null) return _router.go(to);
    Router.neglect(context, () => _router.go(to));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authStateProvider, (_, account) {
      if (account.value != null) _goOn();
    });
    return AppLanguage(
      chosen: ref.watch(localeControllerProvider).value,
      builder: (context, locale) => MaterialApp.router(
        onGenerateTitle: (context) => context.l10n.appTitle,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        scrollBehavior: const AppScrollBehavior(),
        locale: locale,
        theme: DeskiloTheme.light(),
        darkTheme: DeskiloTheme.dark(),
        themeMode: ref.watch(themeControllerProvider).value ?? ThemeMode.system,
        builder: (context, child) => ViewFocusKeeper(child: LanguageNotice(child: child ?? const SizedBox.shrink())),
        routerConfig: _router,
      ),
    );
  }
}

/// The offer of the Demo, which is a page of the whole app.
class _DemoOffer extends StatelessWidget {
  const _DemoOffer();

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const Key('demo-entry'),
    icon: const Icon(Icons.play_circle_outline),
    label: Text(context.l10n.demoEntryAction),
    onPressed: () => context.push('/demo'),
  );
}

/// The page while the whole app is on its way to [address]: how much is there, or that it did not come, and the way to
/// try again.
class _Opening extends ConsumerWidget {
  const _Opening({required this.address, required this.open});

  final Uri address;
  final ValueChanged<Uri> open;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DeferredGate(
    load: ref.watch(wholeAppLoaderProvider),
    loadingKey: const Key('front-door-loading'),
    failedKey: const Key('front-door-failed'),
    retryKey: const Key('front-door-retry'),
    builder: (context) => _Handover(() => open(address)),
  );
}

/// Hands over to the whole app after this frame.
class _Handover extends StatefulWidget {
  const _Handover(this.handOver);

  final VoidCallback handOver;

  @override
  State<_Handover> createState() => _HandoverState();
}

class _HandoverState extends State<_Handover> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.handOver());
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: SizedBox.shrink());
}
