// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3828 -- the app is shown in a language that the web app may still have to fetch. This widget stands above a
// MaterialApp and gives it only a language that is in memory: Flutter's own Localizations shows an empty page while it
// waits for one, and keeps it for good when the fetch fails.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../l10n/app_localizations.dart';
import '../i18n/country_names.dart';
import '../i18n/shown_language.dart';
import '../trace/trace_logger.dart';
import '../ui/inline_banner.dart';
import 'context_l10n.dart';

/// How long the app waits for its language before it is shown in English. The
/// fetch goes on: the language is shown as soon as it is there.
@visibleForTesting
const languageDeadline = Duration(seconds: 15);

/// Fetches the language the app is about to be shown in ([chosen], else the
/// device's), so that the first page is already in it. Never fails and never
/// waits longer than [languageDeadline]: [AppLanguage] asks again and says
/// what is missing.
Future<void> fetchFirstLanguage(Locale? chosen) async {
  final language = _wanted(chosen);
  try {
    await loadAppLocalizations(Locale(language)).timeout(languageDeadline);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('l10n', 'the first language "$language" is not there yet', error: e, stackTrace: st);
  }
}

/// The language a MaterialApp with the locale [chosen] resolves to.
String _wanted(Locale? chosen) =>
    shownLanguage(chosen: chosen, device: WidgetsBinding.instance.platformDispatcher.locales);

/// Builds a MaterialApp in the person's language, once it is in memory.
///
/// At the start it waits for the language; on a later change the page keeps
/// the language it has until the new one is there. A language that cannot be
/// fetched leaves the app in English: [LanguageNotice] says so and tries again.
class AppLanguage extends StatefulWidget {
  const AppLanguage({required this.builder, this.chosen, super.key});

  /// The language the person chose; null follows the device.
  final Locale? chosen;

  /// Builds the MaterialApp with the `locale` it is given.
  final Widget Function(BuildContext context, Locale? locale) builder;

  /// What stands on the page while the first language is fetched.
  static const waitingKey = Key('app-language-waiting');

  /// The person's language when the app shows English because that language
  /// could not be fetched; null when the app is in the person's language. What
  /// is made in the reader's language asks this first ([readerWords]).
  static Locale? missingOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_LanguageScope>()?.missing;

  /// Whether the app is about to change to a language that is being fetched.
  static bool comingOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_LanguageScope>()?.coming ?? false;

  @override
  State<AppLanguage> createState() => _AppLanguageState();
}

/// The strings of the language the person reads: those on the page, or, while
/// the page stands in English for a language that could not be fetched, that
/// language. Throws when it cannot be fetched now either.
Future<AppLocalizations> readerWords(BuildContext context) async {
  final shown = context.l10n;
  final missing = AppLanguage.missingOf(context);
  return missing == null ? shown : loadAppLocalizations(missing);
}

/// The locale the person reads in, also while the page stands in English for a
/// language that could not be fetched; null without localizations.
Locale? readerLocaleOf(BuildContext context) =>
    AppLanguage.missingOf(context) ?? Localizations.maybeLocaleOf(context);

/// Holds which language is wanted, which is shown, and the fetch between them.
class _AppLanguageState extends State<AppLanguage> with WidgetsBindingObserver {
  /// The language the person reads.
  late String _language = _wanted(widget.chosen);

  /// The language on the page; null while the first one is fetched.
  String? _shown;

  /// The language being fetched; null when no fetch is running.
  String? _fetching;

  /// Whether the fetch of [_language] failed or took too long.
  bool _failed = false;
  Timer? _deadline;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _follow();
  }

  @override
  void didUpdateWidget(AppLanguage oldWidget) {
    super.didUpdateWidget(oldWidget);
    _change();
  }

  @override
  void didChangeLocales(List<Locale>? locales) => setState(_change);

  @override
  void dispose() {
    _deadline?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Takes up another language of the person's.
  void _change() {
    final wanted = _wanted(widget.chosen);
    if (wanted == _language) return;
    _language = wanted;
    _failed = false;
    _follow();
  }

  /// Shows [_language] when it is in memory, else fetches it.
  void _follow() {
    if (loadedAppLocalizations(Locale(_language)) != null) {
      _deadline?.cancel();
      _shown = _language;
      _fetching = null;
      _failed = false;
    } else if (_fetching != _language) {
      unawaited(_fetch(_language));
    }
  }

  /// Fetches [language]. Its answer counts only while it is still the wanted one.
  Future<void> _fetch(String language) async {
    _fetching = language;
    _deadline?.cancel();
    _deadline = Timer(languageDeadline, () => _miss(language));
    try {
      await loadAppLocalizations(Locale(language));
      if (mounted && language == _language) setState(_follow);
    } on Object catch (e, st) {
      TraceLogger.instance.error('l10n', 'the language "$language" could not be fetched', error: e, stackTrace: st);
      _miss(language);
    }
  }

  /// Shows English in place of [language].
  void _miss(String language) {
    if (!mounted || language != _language || _fetching != language) return;
    _deadline?.cancel();
    setState(() {
      _fetching = null;
      _failed = true;
      _shown = 'en';
    });
  }

  /// Fetches the missing language again.
  void _retry() => setState(_follow);

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (shown == null) return const _WaitingFrame();
    final there = shown == _language;
    return _LanguageScope(
      missing: _failed ? Locale(_language) : null,
      coming: !there && !_failed,
      fetching: _fetching != null,
      retry: _retry,
      // Null keeps MaterialApp's own resolution of the device's languages.
      child: widget.builder(context, there ? widget.chosen : Locale(shown)),
    );
  }
}

/// What [AppLanguage] tells the widgets below it.
class _LanguageScope extends InheritedWidget {
  const _LanguageScope({
    required this.missing,
    required this.coming,
    required this.fetching,
    required this.retry,
    required super.child,
  });

  /// The person's language that could not be fetched; null when none is.
  final Locale? missing;

  /// Whether the page is about to change its language.
  final bool coming;

  /// Whether a fetch is running now.
  final bool fetching;

  /// Fetches [missing] again.
  final VoidCallback retry;

  @override
  bool updateShouldNotify(_LanguageScope old) =>
      missing != old.missing || coming != old.coming || fetching != old.fetching;
}

/// The page while the first language is fetched: the app's theme and a
/// progress circle, no words.
class _WaitingFrame extends StatelessWidget {
  const _WaitingFrame();

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: englishL10n.appTitle,
    theme: DeskiloTheme.light(),
    darkTheme: DeskiloTheme.dark(),
    // No navigator, so the address the person came with stays the app's own.
    builder: (context, _) => const Scaffold(
      body: Center(child: CircularProgressIndicator(key: AppLanguage.waitingKey)),
    ),
  );
}

/// [child], with one line above it while the app stands in English for a
/// language that could not be fetched, and the way to try again.
class LanguageNotice extends StatelessWidget {
  const LanguageNotice({required this.child, super.key});

  static const bannerKey = Key('language-notice');
  static const retryKey = Key('language-notice-retry');

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_LanguageScope>();
    final missing = scope?.missing;
    if (scope == null || missing == null) return child;
    final l10n = context.l10n;
    final language = localizedLanguageName(l10n, missing.languageCode);
    return Column(
      children: [
        Material(
          child: SafeArea(
            bottom: false,
            child: Semantics(
              liveRegion: true,
              child: InlineBanner(
                key: bannerKey,
                icon: Icons.translate,
                severity: InlineBannerSeverity.info,
                text: scope.fetching ? l10n.languageBeingFetched(language) : l10n.languageNotFetched(language),
                actionLabel: scope.fetching ? null : l10n.commonRetry,
                onAction: scope.fetching ? null : scope.retry,
                actionKey: retryKey,
              ),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
