// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a page says who leads a class: the names joined as the reader's language joins them, the sentence of a class card,
// and one line for each leader with their role where staff read it.
import '../../../core/l10n/lexicon.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_leaders.dart';

/// A name that begins with the sound of i ("Inès", "Hilario", "Yves"), before which Spanish says "e" and not "y"; one
/// that begins with a diphthong ("Hiedra", "Yago") keeps "y".
final _beginsWithI = RegExp(r'^(h?[iíì]|y)(?![aeouáéó])', caseSensitive: false);

/// [names] as one list: "A", "A and B", "A, B and C"; empty for nobody.
String leaderNamesJoined(AppLocalizations l10n, Iterable<String> names) {
  final all = names.toList();
  if (all.length < 2) return all.firstOrNull ?? '';
  final last = all.removeLast();
  final before = all.reduce(l10n.sessionLeadersNext);
  return _beginsWithI.hasMatch(last)
      ? l10n.sessionLeadersLastBeforeI(before, last)
      : l10n.sessionLeadersLast(before, last);
}

/// Who a class is with: "with A, B and C"; null when nobody is named.
String? leadersSentence(AppLocalizations l10n, Iterable<String> names) =>
    names.isEmpty ? null : l10n.sessionLeadersWith(leaderNamesJoined(l10n, names));

/// Who leads a class of [activity], after the activity's word for them: "Tutor: Ana"; "Tutor: name not given" for nobody
/// in [names]. Null without an activity: the page then says what it says of every class.
String? activityLeaderText(AppLocalizations l10n, ActivityWords? activity, Iterable<String> names) {
  if (activity == null) return null;
  final role = lexiconWord(
    l10n,
    key: 'sessionTimetablePractitioner',
    fallback: l10n.sessionTimetablePractitioner,
    activity: activity,
  );
  final who = leaderNamesJoined(l10n, names);
  return who.isEmpty ? l10n.sessionLeaderNotNamed(role) : l10n.sessionLeaderSaid(role, who);
}

/// [leader] and what they do: "Ana, teacher", or a teacher as their [activity] says it.
String _withRole(AppLocalizations l10n, SessionLeader leader, ActivityWords? activity) => switch (leader.role) {
  LeaderRole.teacher when activity != null => activityLeaderText(l10n, activity, [leader.name])!,
  LeaderRole.teacher => l10n.sessionLeadersNameTeacher(leader.name),
  LeaderRole.organiser => l10n.sessionLeadersNameOrganiser(leader.name),
};

/// Where a session is and who leads it, for staff: the [room] and the one person's name on a line, or the room and then
/// a line for each of several [leaders] with their role. [practitioner] is the name read without leaders. A session of an
/// [activity] says who teaches it in the activity's word; one organiser alone stays a name.
String sessionWhereAndWho(
  AppLocalizations l10n, {
  required String? room,
  required List<SessionLeader> leaders,
  required String practitioner,
  ActivityWords? activity,
}) {
  final named = [for (final l in leaders) if (l.name.isNotEmpty) l];
  if (named.length > 1) return [?room, for (final l in named) _withRole(l10n, l, activity)].where(_said).join('\n');
  final one = named.firstOrNull?.name ?? practitioner, teaches = named.firstOrNull?.teaches ?? true;
  final who = one.isEmpty || !teaches ? one : activityLeaderText(l10n, activity, [one]) ?? one;
  return [?room, who].where(_said).join(' · ');
}

bool _said(String words) => words.isNotEmpty;
