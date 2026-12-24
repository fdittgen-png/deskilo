// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a page says who leads a class: the names joined as the reader's language joins them, the sentence of a class card,
// and one line for each leader with their role where staff read it.
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../l10n/app_localizations.dart';
import '../domain/session_leaders.dart';
import '../domain/session_timetable.dart' show TimetableEntry;

/// A name that begins with the sound of i ("Inès", "Hilario", "Yves"), before which Spanish says "e" and not "y"; one
/// that begins with a diphthong ("Hiedra", "Yago") keeps "y".
final _beginsWithI = RegExp(r'^(h?[iíì]|y)(?![aeouáéó])', caseSensitive: false);

/// [names] as one list: "A", "A and B", "A, B and C"; empty for nobody.
@visibleForTesting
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

/// [leader] and what they do: "Ana, teacher".
String _withRole(AppLocalizations l10n, SessionLeader leader) => switch (leader.role) {
  LeaderRole.teacher => l10n.sessionLeadersNameTeacher(leader.name),
  LeaderRole.organiser => l10n.sessionLeadersNameOrganiser(leader.name),
};

/// Where a session is and who leads it, for staff: the [room] and the one person's name on a line, or the room and then
/// a line for each of several [leaders] with their role. [practitioner] is the name read without leaders.
String sessionWhereAndWho(
  AppLocalizations l10n, {
  required String? room,
  required List<SessionLeader> leaders,
  required String practitioner,
}) {
  final named = [for (final l in leaders) if (l.name.isNotEmpty) l];
  if (named.length > 1) return [?room, for (final l in named) _withRole(l10n, l)].where(_said).join('\n');
  return [?room, named.firstOrNull?.name ?? practitioner].where(_said).join(' · ');
}

bool _said(String words) => words.isNotEmpty;

/// Who gives [entry] of the timetable, by the [names] of the business's practitioners: its leaders where they were read
/// with it, else its practitioner alone. Empty while their names are not known.
String timetableLeaderNames(AppLocalizations l10n, TimetableEntry entry, Map<String, String> names) => leaderNamesJoined(
  l10n,
  [
    for (final id in entry.leaders.isEmpty ? [entry.practitionerId] : entry.leaders.map((l) => l.practitionerId))
      ?names[id],
  ],
);
