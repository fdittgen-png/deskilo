// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the timetable kept in memory (the Demo's, and the tests'): entries and their revision, under the
// rules the server applies (1074) that a fake can hold -- a change from an old revision is refused (DKO05), the bounds of
// the table are checked; the sessions it would make are counted with the same walk the form previews.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/codes/dk_code.dart';
import '../../../core/codes/pg_code.dart';
import '../domain/session_timetable.dart';

class InMemorySessionTimetable implements SessionTimetableRepository {
  /// [today] is the business's day the sessions are made from; [location] its zone; [entries] those each business starts
  /// with (the Demo's), by business.
  InMemorySessionTimetable({
    required this.today,
    required this.location,
    Map<String, List<TimetableEntry>> entries = const {},
    this.productWeeksAhead = 8,
  }) : _entries = {
         for (final e in entries.entries) e.key: [...e.value],
       };

  final DateTime Function() today;
  final tz.Location Function() location;

  /// The weeks ahead a business that never set them gets.
  final int productWeeksAhead;
  final Map<String, List<TimetableEntry>> _entries;
  final Map<String, int> _weeks = {};
  int _next = 0;

  PostgrestException _check(String what) => PostgrestException(
    message: 'check: $what',
    code: PgCode.checkViolation,
    details: what,
  );

  @override
  Future<List<TimetableEntry>> entries(String workspaceId) async =>
      [...(_entries[workspaceId] ?? const [])]..sort(
        (a, b) => a.weekday != b.weekday
            ? a.weekday.compareTo(b.weekday)
            : a.startMinute.compareTo(b.startMinute),
      );

  @override
  Future<TimetableSaved> saveEntry(
    String workspaceId,
    TimetableEntryDraft draft, {
    String? id,
    int? expectedRevision,
  }) async {
    if (timetableProblems(draft, roomNeeded: false).isNotEmpty) {
      throw _check('timetable_entry');
    }
    final all = _entries.putIfAbsent(workspaceId, () => []);
    final at = id == null ? -1 : all.indexWhere((e) => e.id == id);
    final before = at >= 0 ? all[at] : null;
    if (before != null && before.revision != expectedRevision) {
      throw PostgrestException(
        message: 'the entry changed',
        code: DkCode.dko05,
        details: '${before.revision}',
      );
    }
    final entry = TimetableEntry(
      id: before?.id ?? '$workspaceId-entry-${_next++}',
      serviceId: draft.serviceId,
      practitionerId: draft.practitionerId,
      roomId: draft.roomId,
      courseSeriesId: draft.courseSeriesId,
      weekday: draft.weekday,
      startMinute: draft.startMinute,
      durationMinutes: draft.durationMinutes,
      bufferBeforeMinutes: draft.bufferBeforeMinutes,
      bufferAfterMinutes: draft.bufferAfterMinutes,
      capacity: draft.capacity,
      validFrom: draft.validFrom,
      validUntil: draft.validUntil,
      dstPolicy: draft.dstPolicy,
      retired: draft.retired,
      revision: (before?.revision ?? 0) + 1,
    );
    if (at >= 0) {
      all[at] = entry;
    } else {
      all.add(entry);
    }
    final day = today();
    final made = draft.retired
        ? 0
        : occurrencesOf(
            draft,
            location: location(),
            from: day,
            until: day.add(Duration(days: 7 * await weeksAhead(workspaceId))),
          ).length;
    return TimetableSaved(
      entryId: entry.id,
      revision: entry.revision,
      made: before == null ? made : 0,
      changed: before == null ? 0 : made,
    );
  }

  @override
  Future<int> weeksAhead(String workspaceId) async =>
      _weeks[workspaceId] ?? productWeeksAhead;

  @override
  Future<void> setWeeksAhead(String workspaceId, int weeks) async {
    if (weeks < 1 || weeks > 52) throw _check('generate_weeks_ahead');
    _weeks[workspaceId] = weeks;
  }
}
