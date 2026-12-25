// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours of the classes held, per teacher: added up from the rows behind the figures of the classes. Pure Dart.
library;

import '../../../core/text/collation.dart';
import 'session_kpi_rows.dart';

/// How long one teacher gave classes.
typedef TeacherHoursRow = ({String id, String name, int minutes});

/// The hours of the classes of a period, per teacher.
class TeacherHours {
  const TeacherHours({
    required this.teachers,
    this.othersMinutes = 0,
    this.nobodyMinutes = 0,
    this.shared = false,
    this.withheld = false,
    this.unreadable = false,
  });

  /// One row for each teacher, by name.
  final List<TeacherHoursRow> teachers;

  /// The time of the classes with a teacher who is not shown alone; such a class counts once here.
  final int othersMinutes;

  /// The time of the classes nobody is named for.
  final int nobodyMinutes;

  /// Whether some class had more than one teacher and counts for each of them.
  final bool shared;

  /// The classes may not be shown one by one, so there are no hours either.
  final bool withheld;

  /// The answer does not say when some class ended, so no hours can be given: they are never guessed.
  final bool unreadable;

  /// Whether there is nothing to show.
  bool get isEmpty => teachers.isEmpty && othersMinutes == 0 && nobodyMinutes == 0;
}

/// Adds up [rows], each teacher under [name] when there is one. The length of a class is the time between its two
/// instants, so a class over the change of the clock counts the minutes it really took. A class without an end, or with
/// one before its start, makes the whole unreadable.
TeacherHours teacherHoursOf(Iterable<SessionHeldRow> rows, {String Function(String id, String name)? name}) {
  final minutes = <String, int>{}, names = <String, String>{};
  var others = 0, nobody = 0, shared = false;
  for (final row in rows) {
    final length = row.endsAt?.difference(row.at).inMinutes;
    if (length == null || length < 0) return const TeacherHours(teachers: [], unreadable: true);
    for (final t in row.teachers) {
      minutes[t.id] = (minutes[t.id] ?? 0) + length;
      names[t.id] = name == null ? t.name : name(t.id, t.name);
    }
    if (row.teachersWithheld) others += length;
    if (row.teachers.isEmpty && !row.teachersWithheld) nobody += length;
    shared = shared || row.teachers.length + (row.teachersWithheld ? 1 : 0) > 1;
  }
  final teachers = [for (final MapEntry(key: id, value: m) in minutes.entries) (id: id, name: names[id]!, minutes: m)]
    ..sort((a, b) {
      final by = compareNames(a.name, b.name);
      return by != 0 ? by : a.id.compareTo(b.id);
    });
  return TeacherHours(teachers: teachers, othersMinutes: others, nobodyMinutes: nobody, shared: shared);
}
