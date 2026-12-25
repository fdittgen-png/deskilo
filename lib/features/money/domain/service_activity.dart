// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What makes a category of services an activity (yoga beside languages): which kind of activity it is, and the words, the
// booking rules, the rooms and the teachers it has of its own. What it leaves out stays the business's. Beside it, what a
// sheet sends of a change: only the fields that changed, since a field the server is not sent stays as it is.
import 'package:meta/meta.dart';

/// A booking rule an activity can have of its own: [key] as the server names it, [setting] the business's setting it stands
/// in for.
enum ActivityRule {
  opensDays('opens_days', 'sessions.booking_opens_days'),
  closesMinutes('closes_minutes', 'sessions.booking_closes_minutes'),
  cancelHours('cancel_hours', 'sessions.cancel_deadline_hours'),
  lateCost('late_cost', 'sessions.late_cancel_cost'),
  noShowCost('no_show_cost', 'sessions.no_show_cost'),
  minParticipants('min_participants', 'sessions.min_participants'),
  maxPlaces('max_places', 'sessions.max_places_per_person'),
  waitingList('waiting_list', 'sessions.waiting_list'),
  promoteUntilMinutes('promote_until_minutes', 'sessions.waiting_promote_until_minutes');

  const ActivityRule(this.key, this.setting);
  final String key;
  final String setting;

  /// The column of public.service_categories that keeps it.
  String get column => 'session_$key';
}

/// A room or a person an activity can name; [retired]: kept where it stands already, not offered.
typedef ActivityOption = ({String id, String name, bool retired});

/// What a category says of itself as an activity.
@immutable
class ServiceActivity {
  const ServiceActivity({
    this.variant,
    this.words = const {},
    this.rules = const {},
    this.roomIds = const {},
    this.practitionerIds = const {},
  });

  /// The kind of activity, a code of the registry; null: a category like any other.
  final String? variant;

  /// Its own words by language and key.
  final Map<String, Map<String, String>> words;

  /// Its own booking rules; one left out follows the business.
  final Map<ActivityRule, Object> rules;

  /// Its rooms; none: all of the business. Null: they could not be read.
  final Set<String>? roomIds;

  /// Who teaches in it; none: everybody who gives its services. Null: they could not be read.
  final Set<String>? practitionerIds;

  /// The same activity with the rooms and the people of a later read.
  ServiceActivity withPlaces({required Set<String>? roomIds, required Set<String>? practitionerIds}) => ServiceActivity(
    variant: variant,
    words: words,
    rules: rules,
    roomIds: roomIds,
    practitionerIds: practitionerIds,
  );

  /// What a save sends to make this activity [next]: the fields that differ and nothing else, null for a word or a rule
  /// taken away. Rooms or people [next] does not know are never sent, so that a failed read empties nothing.
  Map<String, Object?> changesTo(ServiceActivity next) {
    final changedWords = <String, Map<String, String?>>{};
    for (final locale in {...words.keys, ...next.words.keys}) {
      final had = words[locale] ?? const <String, String>{};
      final has = next.words[locale] ?? const <String, String>{};
      final changed = {
        for (final key in {...had.keys, ...has.keys})
          if (had[key] != has[key]) key: has[key],
      };
      if (changed.isNotEmpty) changedWords[locale] = changed;
    }
    final changedRules = {
      for (final rule in ActivityRule.values)
        if (rules[rule] != next.rules[rule]) rule.key: next.rules[rule],
    };
    return {
      if (variant != next.variant) 'variant': next.variant,
      if (changedWords.isNotEmpty) 'words': changedWords,
      if (changedRules.isNotEmpty) 'rules': changedRules,
      if (_changed(roomIds, next.roomIds)) 'room_ids': [...next.roomIds!]..sort(),
      if (_changed(practitionerIds, next.practitionerIds)) 'practitioner_ids': [...next.practitionerIds!]..sort(),
    };
  }

  /// Whether the list [next] is known and says something else than [held].
  static bool _changed(Set<String>? held, Set<String>? next) =>
      next != null && held != null && (held.length != next.length || !held.containsAll(next));
}
