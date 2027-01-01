// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The answer to a saved timetable entry: its revision, and what became of its sessions.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'class_stays.dart';

/// What the server answers to a saved entry: its id and revision, and what became of its sessions.
@immutable
class TimetableSaved {
  const TimetableSaved({
    required this.entryId,
    required this.revision,
    this.made = 0,
    this.changed = 0,
    this.cancelled = 0,
    this.affected = 0,
    this.skipped = const [],
    this.staying = const [],
  });

  factory TimetableSaved.fromJson(Map<String, Object?> json) {
    final r = JsonReader.of(json, context: 'session_entry_save');
    final sessions = JsonReader.of(
      r.objectOrEmpty('sessions'),
      context: 'session_entry_save.sessions',
    );
    return TimetableSaved(
      entryId: r.string('entry_id'),
      revision: r.integer('revision'),
      made: sessions.intOrNull('made') ?? 0,
      changed: sessions.intOrNull('changed') ?? 0,
      cancelled: sessions.intOrNull('cancelled') ?? 0,
      affected: sessions.list('affected').length,
      staying: classesStayingIn(sessions),
      // #4690 -- the occurrences the run did not make: their room's place is booked then
      skipped: [
        for (final s in sessions.list('skipped'))
          ?(s is Map<String, Object?> ? DateTime.tryParse(JsonReader.of(s, context: 'skipped').stringOr('date')) : null),
      ],
    );
  }

  final String entryId;
  final int revision;
  final int made;
  final int changed;
  final int cancelled;

  /// Booked sessions the change would have touched, kept as they are.
  final int affected;

  /// #4690 -- the days whose session was not made because a booking holds the room's place then.
  final List<DateTime> skipped;

  /// The classes that stay as they are, having begun or their new hour being over.
  final List<ClassStays> staying;
}
