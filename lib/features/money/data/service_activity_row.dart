// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What makes a category an activity, as the server writes it: a row of the table has a column for each booking rule and no
// rooms or people, which have tables of their own; the answer of the save has the rules as one object and both lists.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../domain/service_activity.dart';

/// The activity [json] says. The rooms and the people are null where it does not carry them.
ServiceActivity serviceActivityFromJson(Object? json) {
  final r = JsonReader.of(json, context: 'service_categories');
  final rules = r.objectOrNull('rules');
  final words = r.objectOrEmpty('words');
  Set<String>? ids(String key) => r.raw(key) == null ? null : {...r.strings(key)};
  return ServiceActivity(
    variant: r.stringOrNull('variant'),
    words: {
      for (final MapEntry(key: locale, :value) in words.entries)
        locale: {
          for (final MapEntry(:key, value: word) in (value! as Map).entries)
            if (word is String) '$key': word,
        },
    },
    rules: {
      for (final rule in ActivityRule.values) rule: ?(rules == null ? r.raw(rule.column) : rules.raw(rule.key)),
    },
    roomIds: ids('room_ids'),
    practitionerIds: ids('practitioner_ids'),
  );
}

/// The activity [held] after a save that sent [changes], as the server keeps it: a field not named stays, and so does a word or
/// a rule inside one.
ServiceActivity serviceActivityAfter(ServiceActivity held, Map<String, Object?> changes) {
  final sentWords = (changes['words'] as Map?) ?? const <Object?, Object?>{};
  final sentRules = (changes['rules'] as Map?) ?? const <Object?, Object?>{};
  Map<String, String> wordsOf(String locale) => {
    for (final MapEntry(:key, :value) in {...?held.words[locale], ...?(sentWords[locale] as Map?)}.entries)
      if (value case final String word) '$key': word,
  };
  return ServiceActivity(
    variant: changes.containsKey('variant') ? changes['variant'] as String? : held.variant,
    words: {
      for (final locale in {...held.words.keys, ...sentWords.keys.cast<String>()})
        if (wordsOf(locale) case final kept when kept.isNotEmpty) locale: kept,
    },
    rules: {
      for (final rule in ActivityRule.values)
        rule: ?(sentRules.containsKey(rule.key) ? sentRules[rule.key] : held.rules[rule]),
    },
    roomIds: changes.containsKey('room_ids') ? {...changes['room_ids']! as List<String>} : held.roomIds,
    practitionerIds: changes.containsKey('practitioner_ids') ? {...changes['practitioner_ids']! as List<String>} : held.practitionerIds,
  );
}
