// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3848 — the seam between the app and the Demo's deferred library.
//
// The one place that imports `demo_runtime.dart` (`deferred as runtime`):
// on the web the Demo's code and seed data are a separate download, fetched
// when the Demo is entered. On the other platforms a deferred library is
// part of the binary and `loadLibrary()` completes at once, so tests need
// no loader of their own.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_localizations.dart';
import '../browser/page_reload.dart';
import '../l10n/app_language.dart';
import '../l10n/context_l10n.dart';
import '../locale/locale_controller.dart';
import '../theme/theme_controller.dart';
import '../trace/trace_logger.dart';
import 'demo_link.dart';
import 'demo_runtime.dart' deferred as runtime;
import 'look_runtime.dart' deferred as look;

/// A deferred library, fetched once; a failed fetch is asked for again.
class _Part {
  _Part(this._fetch);

  final Future<void> Function() _fetch;
  bool _loaded = false;
  Future<void>? _loading;

  Future<void> load() async {
    // A flag, not the finished future: a future keeps the zone it completed
    // in, and a test's zone is gone by the next test.
    if (_loaded) return;
    try {
      await (_loading ??= _fetch());
      _loaded = true;
    } on Object {
      _loading = null;
      rethrow;
    }
  }
}

final _demo = _Part(() => runtime.loadLibrary());
final _look = _Part(() => look.loadLibrary());

/// Fetches the Demo's deferred library (once; a failed fetch is asked for again).
@visibleForTesting
Future<void> loadDemoLibrary() => _demo.load();

/// Fetches what a visit to the made-up businesses needs; the page in front of them calls it before a visit begins.
Future<void> loadLookLibrary() => _look.load();

/// How the Demo's library is fetched. Tests override it to hold or fail the
/// fetch; the default is the deferred import.
@visibleForTesting
final demoLibraryLoaderProvider = Provider<Future<void> Function()>(
  (ref) => loadDemoLibrary,
);

/// #4831 -- the page as the Demo's loading sees it: whether the browser is online, and how to reload it. Tests override
/// it.
final demoPageProvider = Provider<({bool Function() online, bool Function() reload})>(
  (ref) => (online: pageIsOnline, reload: reloadPage),
);

/// #4831 -- whether [error], a failed fetch of the Demo's library, comes from a build published since this page was
/// loaded: the part is gone while the browser is online. A reload then fetches one build whole; offline, it would not.
bool demoNeedsReload(WidgetRef ref, Object error) =>
    error is DeferredLoadException && ref.read(demoPageProvider).online();

/// Fetches the Demo's library, then builds the session's fixture, looking
/// through whoever opens [link]. The entry sheet calls it before
/// anything is committed, so a Demo that cannot start changes nothing.
Future<void> startDemoSession(WidgetRef ref, DemoLink? link) async {
  await _loadForDemo(ref);
  runtime.startDemoSession(ref, link);
}

/// Fetches what a Demo session is built from: its library, and the language its
/// places and goods are named in. Without that language they are in English.
Future<void> _loadForDemo(WidgetRef ref) async {
  // As the app knows it now: it is shown in this language already. A choice that was not read is not waited for, and the
  // device's language stands in.
  final chosen = ref.read(localeControllerProvider).value;
  await ref.read(demoLibraryLoaderProvider)();
  await fetchFirstLanguage(chosen);
}

/// The Demo environment around [child], once its library is fetched.
///
/// Meanwhile the app's own loading state shows; a failed fetch says so and
/// offers to try again.
class DemoGate extends ConsumerWidget {
  const DemoGate({required this.child, super.key});

  static const Key loadingKey = Key('demo-gate-loading');
  static const Key failedKey = Key('demo-gate-failed');
  static const Key retryKey = Key('demo-gate-retry');

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      _PartGate(load: ref.read(demoLibraryLoaderProvider), builder: () => runtime.buildDemoWorkspace(child));
}

/// Fetches the library of a visit, and what was chosen on this device: the visit begins in the language and the theme of the person's own
/// app, which after a reload has not been on the screen yet.
Future<void> _loadForLook(WidgetRef ref) async {
  final chosen = [ref.read(localeControllerProvider.future), ref.read(themeControllerProvider.future)];
  await loadLookLibrary();
  try {
    await Future.wait(chosen);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('look', 'what was chosen on this device was not read', error: e, stackTrace: st);
  }
}

/// The visit's environment around [child], once its library is fetched; the same way in as [DemoGate].
class LookGate extends ConsumerWidget {
  const LookGate({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      _PartGate(load: () => _loadForLook(ref), builder: () => look.buildLookWorkspace(child));
}

class _PartGate extends ConsumerStatefulWidget {
  const _PartGate({required this.load, required this.builder});

  final Future<void> Function() load;
  final Widget Function() builder;

  @override
  ConsumerState<_PartGate> createState() => _PartGateState();
}

class _PartGateState extends ConsumerState<_PartGate> {
  late Future<void> _load = _loadForGate();

  /// The library, and the device's language. No provider is read for the language a person chose: the container
  /// here is the live app's, and the app's start has fetched that one.
  Future<void> _loadForGate() async {
    await widget.load();
    await fetchFirstLanguage(null);
  }

  void _retry() {
    final again = _loadForGate();
    setState(() {
      _load = again;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _load,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const _GateFrame(
          child: Center(
            child: CircularProgressIndicator(key: DemoGate.loadingKey),
          ),
        );
      }
      if (snapshot.hasError) {
        // #4831 -- a build published since this page opened: reloading fetches it whole; trying again would not
        final reload = demoNeedsReload(ref, snapshot.error!);
        return _GateFrame(
          child: Builder(
            builder: (context) => Center(
              key: DemoGate.failedKey,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      reload
                          ? context.l10n.demoNewVersion
                          : context.l10n.demoEntryFailed,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      key: DemoGate.retryKey,
                      onPressed: reload
                          ? () {
                              if (!ref.read(demoPageProvider).reload()) {
                                _retry();
                              }
                            }
                          : _retry,
                      child: Text(
                        reload
                            ? context.l10n.demoReloadPage
                            : context.l10n.commonRetry,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      return widget.builder();
    },
  );
}

/// The app's frame while the Demo's library is not there yet: the app's theme
/// and the device's language, nothing of the Demo. It reads no provider: the
/// container below the entry flag is the live app's, and a read here would
/// start its repositories for a visitor who is leaving them.
class _GateFrame extends StatelessWidget {
  const _GateFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AppLanguage(
    builder: (context, locale) => MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      theme: DeskiloTheme.light(),
      darkTheme: DeskiloTheme.dark(),
      // No navigator: the address the visitor arrived on belongs to the Demo's
      // own router, which takes it once the library is there. A `home` would
      // make this frame try that address itself and report it as unknown.
      builder: (context, _) => Scaffold(body: LanguageNotice(child: child)),
    ),
  );
}
