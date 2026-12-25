// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The web app starts with English alone in memory: the person's language is
// waited for, and one that cannot be fetched never leaves an empty page.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/core/l10n/app_language.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_floor_plan_repository.dart';
import '../helpers/mock_providers.dart';

/// An app that says its language's word for "Try again".
Widget _app({Locale? chosen}) => AppLanguage(
  chosen: chosen,
  builder: (context, locale) => MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => LanguageNotice(child: child!),
    home: Builder(builder: (context) => Text('word: ${context.l10n.commonCancel}')),
  ),
);

void main() {
  // The words of the languages, read while all of them are in memory.
  late Map<String, AppLocalizations> words;
  setUp(() => words = {
    for (final l in AppLocalizations.supportedLocales) l.languageCode: lookupAppLocalizations(l),
  });
  tearDown(() async {
    forgetFetchedLanguages();
    for (final l in AppLocalizations.supportedLocales) {
      await loadAppLocalizations(l);
    }
  });
  Finder word(String language) => find.text('word: ${words[language]!.commonCancel}');

  /// The device reads French.
  void french(WidgetTester tester) {
    tester.platformDispatcher.localesTestValue = const [Locale('fr', 'FR')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  }

  /// The app with what it shows once nothing moves any more.
  Future<void> settled(WidgetTester tester, Widget app) async {
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
  }

  testWidgets('a French start waits for French and shows no English meanwhile', (tester) async {
    french(tester);
    final fetch = Completer<void>();
    forgetFetchedLanguages(beforeFetch: (_) => fetch.future);
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(AppLanguage.waitingKey), findsOneWidget);
    expect(word('en'), findsNothing);

    fetch.complete();
    await tester.pumpAndSettle();
    expect(word('fr'), findsOneWidget);
    expect(find.byKey(LanguageNotice.bannerKey), findsNothing);
  });

  testWidgets('a language that cannot be fetched: English, one line, and Try again', (tester) async {
    french(tester);
    var broken = true;
    forgetFetchedLanguages(beforeFetch: (_) async {
      if (broken) throw StateError('no network');
    });
    await settled(tester, _app());
    expect(word('en'), findsOneWidget);
    expect(find.text(words['en']!.languageNotFetched('French')), findsOneWidget);

    await tester.tap(find.byKey(LanguageNotice.retryKey));
    await tester.pumpAndSettle();
    expect(find.byKey(LanguageNotice.retryKey), findsOneWidget, reason: 'it can be tried again and again');

    broken = false;
    await tester.tap(find.byKey(LanguageNotice.retryKey));
    await tester.pumpAndSettle();
    expect(word('fr'), findsOneWidget);
    expect(find.byKey(LanguageNotice.bannerKey), findsNothing);
  });

  testWidgets('a fetch without an answer: English after the deadline, French when it comes', (tester) async {
    french(tester);
    final fetch = Completer<void>();
    forgetFetchedLanguages(beforeFetch: (_) => fetch.future);
    await tester.pumpWidget(_app());
    await tester.pump(languageDeadline);
    await tester.pump();
    expect(word('en'), findsOneWidget);
    expect(find.byKey(LanguageNotice.bannerKey), findsOneWidget);

    fetch.complete();
    await tester.pumpAndSettle();
    expect(word('fr'), findsOneWidget);
    expect(find.byKey(LanguageNotice.bannerKey), findsNothing);
  });

  testWidgets('another language chosen later: the page keeps its own until the new one is there', (tester) async {
    final fetch = Completer<void>();
    forgetFetchedLanguages(beforeFetch: (language) async {
      if (language == 'it') await fetch.future;
    });
    await settled(tester, _app(chosen: const Locale('de')));
    expect(word('de'), findsOneWidget);

    await tester.pumpWidget(_app(chosen: const Locale('it')));
    await tester.pump(const Duration(seconds: 1));
    expect(word('de'), findsOneWidget);

    fetch.complete();
    await tester.pumpAndSettle();
    expect(word('it'), findsOneWidget);
  });

  testWidgets('what is made for the reader asks for the missing language, not for English', (tester) async {
    french(tester);
    forgetFetchedLanguages(beforeFetch: (_) async => throw StateError('no network'));
    await settled(tester, _app());
    final page = tester.element(word('en'));
    // The fetch is a real wait, which the test's fake clock never ends.
    await tester.runAsync(() => expectLater(readerWords(page), throwsStateError));

    forgetFetchedLanguages();
    final fetched = await tester.runAsync(() => readerWords(page));
    expect(fetched?.localeName, 'fr');
  });

  testWidgets('the whole app without its language: the page is there and usable', (tester) async {
    french(tester);
    var broken = true;
    forgetFetchedLanguages(beforeFetch: (_) async {
      if (broken) throw StateError('no network');
    });
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(floorPlan: FakeFloorPlanRepository()..seedSmallPlan()),
      child: const DeskiloApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(ShellBottomBar), findsOneWidget);
    expect(find.byKey(LanguageNotice.bannerKey), findsOneWidget);
    expect(tester.takeException(), isNull);

    broken = false;
    await tester.tap(find.byKey(LanguageNotice.retryKey));
    await tester.pumpAndSettle();
    expect(find.byKey(LanguageNotice.bannerKey), findsNothing);
    expect(tester.element(find.byType(ShellBottomBar)).l10n.localeName, 'fr');
  });
}
