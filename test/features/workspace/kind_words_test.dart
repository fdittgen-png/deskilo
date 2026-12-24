// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3641 — a business kind speaks its own words on the sessions surface: the
// business's own word wins, then its kind's, then the product's; a second
// business of another kind reads its own; a kind without words changes nothing.
import 'package:deskilo/core/l10n/lexicon.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/presentation/kind_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<String> _render(
  WidgetTester tester,
  String key,
  String fallback, {
  Locale locale = const Locale('en'),
}) async {
  late String out;
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) {
          out = lexiconText(context, key: key, fallback: fallback);
          return const SizedBox();
        },
      ),
    ),
  );
  return out;
}

void main() {
  tearDown(Lexicon.reset);

  test('each kind names who gives its sessions and what they are', () {
    final en = lookupAppLocalizations(const Locale('en'));
    String? word(KnownBusinessKind k, String key) => kindWord(k, en, key);
    expect(
      word(KnownBusinessKind.studio, 'sessionPractitionersTitle'),
      en.lexiconWordTeachers,
    );
    expect(
      word(KnownBusinessKind.studio, 'sessionBookingTitle'),
      isNull,
      reason: 'a studio gives classes: the product word',
    );
    expect(
      word(KnownBusinessKind.practice, 'sessionBookingTitle'),
      en.lexiconWordAppointments,
    );
    expect(
      word(KnownBusinessKind.practice, 'sessionTimetablePractitioner'),
      en.lexiconWordTherapist,
    );
    expect(
      word(KnownBusinessKind.salon, 'sessionTimetableService'),
      en.lexiconWordAppointment,
    );
    expect(
      word(KnownBusinessKind.salon, 'sessionPractitionersTitle'),
      en.lexiconWordStylists,
    );
    expect(
      word(KnownBusinessKind.studio, 'legendFree'),
      isNull,
      reason: 'only the sessions surface',
    );
  });

  test('a sentence about the people of the business names them as the kind does', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      String? said(KnownBusinessKind k) => kindWord(k, l10n, 'sessionPlannerBookedNotNotified');
      for (final kind in [KnownBusinessKind.practice, KnownBusinessKind.salon]) {
        expect(said(kind), l10n.sessionPlannerBookedNotNotifiedClients);
        expect(said(kind)!.toLowerCase(), contains(l10n.lexiconWordClients.toLowerCase()));
      }
      expect(said(KnownBusinessKind.studio), isNull, reason: 'a studio has members');
    }
  });

  test('a kind without words, or none, installs nothing', () {
    expect(kindWordsOf('coworking'), isNull);
    expect(kindWordsOf(null), isNull);
    expect(kindWordsOf('unknown-kind'), isNull);
    expect(kindWordsOf('practice'), isNotNull);
  });

  test('every word a kind gives is a sessions key of the allow-list', () {
    final en = lookupAppLocalizations(const Locale('en'));
    for (final kind in KnownBusinessKind.values) {
      for (final key in lexiconAllowList.keys) {
        if (kindWord(kind, en, key) != null) {
          expect(
            lexiconAllowList[key]!.surface,
            LexiconSurface.sessions,
            reason: '${kind.code}: $key',
          );
        }
      }
    }
  });

  testWidgets(
    'the business word wins over its kind, the kind over the product',
    (tester) async {
      expect(
        await _render(tester, 'sessionPractitionersTitle', 'Practitioners'),
        'Practitioners',
      );

      Lexicon.installKindWords(kindWordsOf('practice'));
      expect(
        await _render(tester, 'sessionPractitionersTitle', 'Practitioners'),
        'Therapists',
      );
      expect(
        await _render(
          tester,
          'sessionBookingTitle',
          'Classes',
          locale: const Locale('fr'),
        ),
        'Rendez-vous',
      );

      Lexicon.install({
        'en': {'sessionPractitionersTitle': 'Osteopaths'},
      });
      expect(
        await _render(tester, 'sessionPractitionersTitle', 'Practitioners'),
        'Osteopaths',
      );
      expect(
        await _render(tester, 'sessionTimetableService', 'Class'),
        'Appointment',
        reason: 'a key the business did not rename keeps its kind word',
      );
    },
  );

  testWidgets('another business of another kind reads its own words', (
    tester,
  ) async {
    Lexicon.installKindWords(kindWordsOf('salon'));
    expect(
      await _render(tester, 'sessionPractitionersTitle', 'Practitioners'),
      'Stylists',
    );
    Lexicon.installKindWords(kindWordsOf('studio'));
    expect(
      await _render(tester, 'sessionPractitionersTitle', 'Practitioners'),
      'Teachers',
    );
    expect(await _render(tester, 'sessionBookingTitle', 'Classes'), 'Classes');
    Lexicon.installKindWords(kindWordsOf('coworking'));
    expect(
      await _render(tester, 'sessionPractitionersTitle', 'Practitioners'),
      'Practitioners',
    );
  });
}
