// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the parts of a category that is an activity hold while its sheet is open: the kind, the words in the language the
// app is shown in, the rooms, the people and the booking rules. Only what the person changed is sent.
import 'package:flutter/widgets.dart';

import '../../../../core/l10n/lexicon.dart';
import '../../../../core/settings/settings.dart';
import '../../domain/service_activity.dart';

/// The words an activity can have of its own: those of the sessions, in the order of the wording editor.
final List<String> _wordKeys = [
  for (final MapEntry(:key, :value) in lexiconAllowList.entries)
    if (value.surface == LexiconSurface.sessions) key,
];

/// The activity as the sheet holds it; the sheet sends [changes] when it saves.
class ServiceActivityDraft extends ChangeNotifier {
  /// [held] is the activity as it was read, [locale] the language whose words are written here.
  ServiceActivityDraft(ServiceActivity held, {required this.locale})
    : _held = held,
      _variant = held.variant,
      _rooms = held.roomIds,
      _people = held.practitionerIds,
      words = {
        for (final key in _wordKeys) key: TextEditingController(text: held.words[locale]?[key] ?? ''),
      },
      numbers = {
        for (final rule in ActivityRule.values)
          if (!_chosen.contains(rule)) rule: TextEditingController(text: held.rules[rule]?.toString() ?? ''),
      },
      _choices = {for (final rule in _chosen) rule: ?held.rules[rule]};

  /// The rules that are chosen and not typed.
  static const _chosen = {ActivityRule.lateCost, ActivityRule.noShowCost, ActivityRule.waitingList};

  ServiceActivity _held;
  final String locale;

  /// The fields of the words, by key.
  final Map<String, TextEditingController> words;

  /// The fields of the rules that are numbers.
  final Map<ActivityRule, TextEditingController> numbers;
  final Map<ActivityRule, Object> _choices;
  String? _variant;
  Set<String>? _rooms;
  Set<String>? _people;

  /// The kind of activity; null for none.
  String? get variant => _variant;
  set variant(String? value) {
    _variant = value;
    notifyListeners();
  }

  /// The activity as it was read when the sheet opened.
  ServiceActivity get held => _held;

  /// The rooms chosen, null when they could not be read.
  Set<String>? get rooms => _rooms;

  /// The people chosen, null when they could not be read.
  Set<String>? get people => _people;

  /// Adds the room [id], or takes it away.
  void toggleRoom(String id) {
    _rooms = _toggled(_rooms, id);
    notifyListeners();
  }

  /// Adds the person [id], or takes them away.
  void togglePerson(String id) {
    _people = _toggled(_people, id);
    notifyListeners();
  }

  /// [ids] with [id] added or taken away; what could not be read stays so.
  static Set<String>? _toggled(Set<String>? ids, String id) =>
      ids == null ? null : (ids.contains(id) ? ids.difference({id}) : {...ids, id});

  /// Takes the rooms and the people of a later read where the first one failed.
  void adoptPlaces(ServiceActivity read) {
    if ((_rooms != null || read.roomIds == null) && (_people != null || read.practitionerIds == null)) return;
    _held = _held.withPlaces(
      roomIds: _rooms == null ? read.roomIds : _held.roomIds,
      practitionerIds: _people == null ? read.practitionerIds : _held.practitionerIds,
    );
    _rooms ??= read.roomIds;
    _people ??= read.practitionerIds;
    notifyListeners();
  }

  /// The value chosen for [rule]; null follows the business.
  Object? choice(ActivityRule rule) => _choices[rule];

  /// Chooses [value] for [rule]; null follows the business.
  void choose(ActivityRule rule, Object? value) {
    if (value == null) {
      _choices.remove(rule);
    } else {
      _choices[rule] = value;
    }
    notifyListeners();
  }

  /// The value [rule] has here: what was chosen, or the number typed; a text that is no number is given as it is.
  Object? _valueOf(ActivityRule rule) {
    final typed = numbers[rule]?.text.trim();
    if (typed == null) return _choices[rule];
    return typed.isEmpty ? null : int.tryParse(typed) ?? typed;
  }

  /// The activity as the fields say it.
  ServiceActivity get _now {
    final typed = {
      ...?_held.words[locale],
      for (final MapEntry(:key, :value) in words.entries) key: value.text.trim(),
    }..removeWhere((_, word) => word.isEmpty);
    return ServiceActivity(
      variant: _variant,
      words: {
        ..._held.words,
        if (typed.isNotEmpty || _held.words.containsKey(locale)) locale: typed,
      },
      rules: {for (final rule in ActivityRule.values) rule: ?_valueOf(rule)},
      roomIds: _rooms,
      practitionerIds: _people,
    );
  }

  /// What the save sends: the fields that changed since the sheet opened.
  Map<String, Object?> get changes => _held.changesTo(_now);

  /// What is wrong with the rules, by the bounds of the business's own settings in [settings].
  Map<ActivityRule, SettingProblem> problems(SettingsSet settings) => {
    for (final rule in ActivityRule.values)
      if (_valueOf(rule) case final Object value)
        rule: ?settings.definitions[rule.setting]?.check(value),
  };

  @override
  void dispose() {
    for (final field in [...words.values, ...numbers.values]) {
      field.dispose();
    }
    super.dispose();
  }
}
