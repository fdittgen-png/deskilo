// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person has on a project already at the hour somebody plans for them: a word beside the hour, never a block.
import 'project.dart';

/// The first piece of work that lies at an hour, and how many more there are.
typedef AlsoPlanned = ({ProjectEntry first, int more});

/// What among [entries] lies between [start] and [minutes] later, the earliest first; null for nothing. Two that only touch
/// do not count, and neither does work without an hour. Without a length it is asked for the moment alone.
AlsoPlanned? alsoPlanned(Iterable<ProjectEntry> entries, {required DateTime start, required int minutes}) {
  final end = start.add(Duration(minutes: minutes));
  final found = [
    for (final e in entries)
      if (e.atTime case final at? when _meet(start, end, at, at.add(Duration(minutes: e.minutes)))) (at: at, entry: e),
  ]..sort((a, b) => a.at.compareTo(b.at));
  return found.isEmpty ? null : (first: found.first.entry, more: found.length - 1);
}

/// Whether two spans share a moment. A span without a length is the moment itself, and lies in one that begins with it.
bool _meet(DateTime a, DateTime aEnd, DateTime b, DateTime bEnd) =>
    a.isAtSameMomentAs(b) || a.isBefore(bEnd) && b.isBefore(aEnd);
