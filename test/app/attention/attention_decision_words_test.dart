// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question of each kind of request somebody decides, in all five languages: it ends with a question mark, it names who
// it is about or the amount it is about, no language leaves another's words standing, and it holds no name of the software.
// A request missing the person, the amount, the service or the place its question names has none. That every kind of decision has a
// question is held by the inventory of What needs you (test/lint/attention_inventory_test.dart).
import 'package:deskilo/app/attention_decision_words.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const DecisionFacts _facts = (who: 'Chiara Bernard', mine: false, amount: '€60.00', what: 'Coffee');

/// The kinds whose question names nobody: the business itself, or all of its members.
const _aboutTheBusiness = {EventType.matrixChange, EventType.leaseChange, EventType.commitmentVariance, EventType.expenseRepartition};

/// The kinds whose question names an amount.
const _aboutMoney = {
  EventType.payment,
  EventType.expense,
  EventType.serviceCharge,
  EventType.invoicePayment,
  EventType.refund,
  EventType.invoiceWriteoff,
  EventType.expenseSchedule,
  EventType.expenseRepartition,
  EventType.commitmentVariance,
};

/// The kinds that have a question.
final _asked = [
  for (final type in EventType.values)
    if (decisionQuestion(lookupAppLocalizations(const Locale('en')), type, _facts) != null) type,
];

void main() {
  final languages = {for (final locale in AppLocalizations.supportedLocales) locale.languageCode: lookupAppLocalizations(Locale(locale.languageCode))};

  test('each kind of request has a question in each language, naming who and how much', () {
    expect(_asked, isNotEmpty);
    for (final type in _asked) {
      final said = {for (final MapEntry(:key, :value) in languages.entries) key: decisionQuestion(value, type, _facts)};
      for (final MapEntry(key: language, value: question) in said.entries) {
        expect(question, isNotNull, reason: '${type.name}, $language');
        expect(question, endsWith('?'), reason: '${type.name}, $language');
        if (!_aboutTheBusiness.contains(type)) expect(question, contains(_facts.who), reason: '${type.name}, $language');
        if (_aboutMoney.contains(type)) expect(question, contains(_facts.amount), reason: '${type.name}, $language');
        expect(question, isNot(matches(RegExp(r'\b[a-z]+_[a-z_]+\b'))), reason: '${type.name}, $language');
      }
      expect(said.values.toSet(), hasLength(languages.length), reason: '${type.name} reads the same in two languages');
    }
  });

  test('no two kinds ask the same question', () {
    final english = {for (final type in _asked) decisionQuestion(languages['en']!, type, _facts)};
    expect(english, hasLength(_asked.length));
  });

  test('a question that names a person, an amount, a service or a place is not asked without it', () {
    final en = languages['en']!;
    for (final type in _asked.where((type) => !_aboutTheBusiness.contains(type))) {
      expect(decisionQuestion(en, type, (who: '', mine: false, amount: '€60.00', what: 'Coffee')), isNull, reason: type.name);
    }
    for (final type in _aboutMoney) {
      expect(decisionQuestion(en, type, (who: 'Chiara Bernard', mine: false, amount: '', what: 'Coffee')), isNull, reason: type.name);
    }
    for (final type in [EventType.serviceCharge, EventType.leaseChange]) {
      expect(decisionQuestion(en, type, (who: 'Chiara Bernard', mine: false, amount: '€60.00', what: '')), isNull, reason: type.name);
    }
  });
}
