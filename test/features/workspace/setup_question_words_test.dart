// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every question of the setup and every reason of its rules has its words in the five languages: a question added to the
// table without them would stand on the page as its id.
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/setup_question.dart';
import 'package:deskilo/features/workspace/domain/setup_recommendation.dart';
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

  test('what a shop is asked speaks of no member, no space and no meeting room', () {
    final l10n = AppLocalizationsEn();
    for (final q in setupQuestionTable.where((q) => q.askedOf.contains(KnownBusinessKind.shop))) {
      final words = '${l10n.setupQuestion(q.id)} ${l10n.businessExample(q.id)}';
      expect(words, isNot(matches(RegExp(r'\b(member|members|space|desk|meeting room|board)\b'))), reason: q.id);
    }
  });
}
