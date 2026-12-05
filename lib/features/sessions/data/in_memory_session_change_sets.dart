// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's drafts kept in memory (the Demo's, and the tests'), under the rules the server applies
// (1092) that a fake can hold: a draft is saved whole over its revision (DKO05), a publication applies every change in
// order or none -- each change's revision is checked first, a second change to one entry planned on the revision the
// first leaves -- and the same request again answers the first publication.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/session_change_set.dart';
import '../domain/session_timetable.dart';
import 'in_memory_session_timetable.dart';

class InMemorySessionChangeSets implements SessionChangeSetPort {
  InMemorySessionChangeSets(this._timetable);

  final InMemorySessionTimetable _timetable;
  final Map<String, SessionChangeSet> _drafts = {};

  /// The applied count of each request already answered.
  final Map<String, int> _published = {};
  int _next = 0;

  @override
  Future<SessionChangeSet?> draft(String workspaceId) async => _drafts[workspaceId];

  @override
  Future<SessionChangeSet> save(String workspaceId, List<PlanChange> changes, {String? id, int? revision}) async {
    final held = _drafts[workspaceId];
    if (id != null && (held == null || held.id != id)) {
      throw const PostgrestException(message: 'no such draft', code: DkCode.dko01, details: 'set_unknown');
    }
    if (held != null && id != null && held.revision != revision) {
      throw PostgrestException(message: 'the draft changed', code: DkCode.dko05, details: '${held.revision}');
    }
    final saved = SessionChangeSet(
      id: id ?? '$workspaceId-plan-${_next++}',
      revision: id == null ? 1 : held!.revision + 1,
      changes: List.unmodifiable(changes),
    );
    _drafts[workspaceId] = saved;
    return saved;
  }

  @override
  Future<int> publish(String workspaceId, {required String id, required int revision, required String requestId}) async {
    if (_published[requestId] case final applied?) return applied;
    final held = _drafts[workspaceId];
    if (held == null || held.id != id) {
      throw const PostgrestException(message: 'no such draft', code: DkCode.dko01, details: 'set_unknown');
    }
    if (held.revision != revision) {
      throw PostgrestException(message: 'the draft changed', code: DkCode.dko05, details: '${held.revision}');
    }
    await _check(workspaceId, held.changes);
    final revisions = <String, int>{};
    for (final change in held.changes) {
      switch (change) {
        case EntryPlanned(:final entry, :final entryId, :final expectedRevision):
          final saved = await _timetable.saveEntry(
            workspaceId,
            entry,
            id: entryId,
            expectedRevision: entryId == null ? null : revisions[entryId] ?? expectedRevision,
          );
          revisions[saved.entryId] = saved.revision;
        case DatePlanned(:final entryId, :final expectedRevision, :final recurrenceDate, :final change):
          revisions[entryId] = await _timetable.saveDate(
            workspaceId,
            entryId,
            expectedRevision: revisions[entryId] ?? expectedRevision,
            recurrenceDate: recurrenceDate,
            change: change,
          );
      }
    }
    _drafts.remove(workspaceId);
    return _published[requestId] = held.changes.length;
  }

  /// Every change checked before any is applied: its entry at the revision it was planned on (or the one an earlier
  /// change of the draft leaves), its shape within the table's bounds. A refusal names the change (hint item:n).
  Future<void> _check(String workspaceId, List<PlanChange> changes) async {
    final entries = {for (final e in await _timetable.entries(workspaceId)) e.id: e.revision};
    for (final (i, change) in changes.indexed) {
      final hint = 'item:${i + 1}';
      if (change case EntryPlanned(:final entry) when timetableProblems(entry, roomNeeded: false).isNotEmpty) {
        throw PostgrestException(message: 'check: timetable_entry', code: DkCode.dko01, details: 'item_malformed', hint: hint);
      }
      final entryId = change.entryId;
      // a second change to an entry is planned on the revision the first leaves, as the server applies it
      if (entryId == null || _earlier(changes, i, entryId) > 0) continue;
      final expected = switch (change) {
        EntryPlanned(:final expectedRevision) => expectedRevision,
        DatePlanned(:final expectedRevision) => expectedRevision,
      };
      final held = entries[entryId];
      if (held == null) {
        throw PostgrestException(message: 'no such timetable entry', code: DkCode.dko01, details: 'entry_unknown', hint: hint);
      }
      if (held != expected) {
        throw PostgrestException(message: 'the entry changed', code: DkCode.dko05, details: '$held', hint: hint);
      }
    }
  }

  /// How many changes before [index] change [entryId].
  int _earlier(List<PlanChange> changes, int index, String entryId) =>
      changes.take(index).where((c) => c.entryId == entryId).length;
}
