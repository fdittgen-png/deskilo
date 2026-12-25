// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every question of the setup and every reason of its rules has its words in the five languages: a question added to the
// table without them would stand on the page as its id.
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_es.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:deskilo/l10n/app_localizations_it.dart';
import 'package:deskilo/l10n/dictionary_labels.dart';
import 'package:flutter_test/flutter_test.dart';

/// Each language with how its examples and its reasons begin.
final _languages = <AppLocalizations, ({String example, String reason})>{
  AppLocalizationsEn(): (example: 'For example: ', reason: 'Because '),
  AppLocalizationsDe(): (example: 'Zum Beispiel: ', reason: 'Weil '),
  AppLocalizationsFr(): (example: 'Par exemple : ', reason: 'Parce qu'),
  AppLocalizationsEs(): (example: 'Por ejemplo: ', reason: 'Porque '),
  AppLocalizationsIt(): (example: 'Per esempio: ', reason: 'Perché '),
};

/// What each language calls a space: the word a business that books no places never is.
final _spaceWords = <AppLocalizations, RegExp>{
  AppLocalizationsEn(): RegExp(r'\bspaces?\b', caseSensitive: false),
  AppLocalizationsDe(): RegExp(r'\b(Raum|Bereiche?n?|Arbeitsbereich)\b'),
  AppLocalizationsFr(): RegExp(r'\bespaces?\b', caseSensitive: false),
  AppLocalizationsEs(): RegExp(r'\bespacios?\b', caseSensitive: false),
  AppLocalizationsIt(): RegExp(r'\bspazi?o?\b', caseSensitive: false),
};

void main() {
  for (final MapEntry(key: l10n, value: begins) in _languages.entries) {
    test('${l10n.localeName}: every question has its words and its example', () {
      final said = <String>{};
      for (final id in setupQuestions) {
        expect(l10n.setupQuestion(id), isNot(id), reason: 'the question $id has no words');
        expect(said.add(l10n.setupQuestion(id)), isTrue, reason: 'two questions read like $id');
        expect(l10n.businessExample(id), startsWith(begins.example), reason: 'the question $id has no example');
      }
    });

    test('${l10n.localeName}: every reason a rule can give has its words', () {
      final reasons = {
        for (final rules in setupRecommendationRules.values)
          for (final rule in rules) rule.reason,
      };
      for (final id in reasons) {
        expect(l10n.setupReason(id), startsWith(begins.reason), reason: 'the reason $id has no words');
      }
    });
  }

  test('a business is called a business on the page, a space only where a place is meant', () {
    // the outcome of measured use speaks of a room that fills up
    const aboutPlaces = {'bookings_measured'};
    for (final MapEntry(key: l10n, value: word) in _spaceWords.entries) {
      final words = [
        l10n.setupLevelsTitle,
        l10n.setupLevelsIntro,
        l10n.setupLevelsQuestions,
        l10n.setupLevelsSwitchOn,
        l10n.setupLevelsSwitchOff,
        l10n.setupLevelsNoChange,
        l10n.setupLevelsApplied,
        l10n.setupGuideLevelsLink,
        for (final id in setupQuestions) l10n.setupQuestion(id),
        for (final rules in setupRecommendationRules.values)
          for (final rule in rules) l10n.setupReason(rule.reason),
        for (final MapEntry(key: process, value: levels) in setupLevels.entries)
          for (final level in levels)
            if ('${process.name}_${level.id}' case final key when !aboutPlaces.contains(key))
              l10n.setupLevelOutcome(key),
      ];
      for (final text in words) {
        expect(text, isNot(matches(word)), reason: l10n.localeName);
      }
    }
  });

  test('what a shop is asked speaks of no member, no space and no meeting room', () {
    final l10n = AppLocalizationsEn();
    for (final q in setupQuestionTable.where((q) => q.askedOf.contains(KnownBusinessKind.shop))) {
      final words = '${l10n.setupQuestion(q.id)} ${l10n.businessExample(q.id)}';
      expect(words, isNot(matches(RegExp(r'\b(member|members|space|desk|meeting room|board)\b'))), reason: q.id);
    }
  });
}
