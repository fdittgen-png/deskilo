// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's drafts kept in memory (the Demo's, and the tests'), under the rules the server applies
// (1092) that a fake can hold: a draft is saved whole over its revision (DKO05), a publication applies every change in
// order or none -- each change's revision is checked first, a second change to one entry planned on the revision the
// first leaves -- and the same request again answers the first publication; the booked sessions a change keeps as
// they were are named, each once, in the order they start (1131), and so are the classes that stay because they have begun
// or their new hour is over.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/class_stays.dart';
import '../domain/session_change_set.dart';
import '../domain/session_date_statement.dart';
import '../domain/session_timetable.dart';
import 'in_memory_session_timetable.dart';

class InMemorySessionChangeSets implements SessionChangeSetPort {
  InMemorySessionChangeSets(this._timetable, {bool Function(String workspaceId)? notifies})
    : _notifies = notifies ?? ((_) => true);

  final InMemorySessionTimetable _timetable;

  /// #3636 -- whether a business tells the people it moves or calls off (its session notices on).
  final bool Function(String workspaceId) _notifies;

  /// The open drafts of each business, the one saved last at the end.
  final Map<String, List<SessionChangeSet>> _drafts = {};

  /// The open draft [id] of [workspaceId]; null when there is none.
  SessionChangeSet? _open(String workspaceId, String? id) => _drafts[workspaceId]?.where((d) => d.id == id).firstOrNull;

  /// Takes the draft [id] off the open ones.
  void _close(String workspaceId, String id) => _drafts[workspaceId]?.removeWhere((d) => d.id == id);

  /// The answer to each request already answered.
  final Map<String, PlanPublished> _published = {};
  int _next = 0;

  @override
  Future<SessionChangeSet?> draft(String workspaceId) async => _drafts[workspaceId]?.lastOrNull;

  @override
  Future<SessionChangeSet> save(String workspaceId, List<PlanChange> changes, {String? id, int? revision}) async {
    final held = _open(workspaceId, id);
    if (id != null && held == null) {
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
    _close(workspaceId, saved.id);
    (_drafts[workspaceId] ??= []).add(saved);
    return saved;
  }

  /// Which changed dates leave too little time to come from another place: the server reads it, here it is told.
  bool Function(DatePlanned change)? shortWay;

  /// Refuses the first change over a short way that carries no reason, as the server does.
  void _checkWays(List<PlanChange> changes) {
    for (final (at, change) in changes.indexed) {
      if (change is DatePlanned && change.change != null && change.travelReason == null && (shortWay?.call(change) ?? false)) {
        throw PostgrestException(message: 'the time to get there is short', code: DkCode.dko02, details: 'travel_short',
            hint: 'item:${at + 1} ${isoDay(change.recurrenceDate)}');
      }
    }
  }

  @override
  Future<PlanPublished> publish(String workspaceId, {required String id, required int revision, required String requestId}) async {
    if (_published[requestId] case final answered?) return answered;
    final held = _open(workspaceId, id);
    if (held == null) {
      throw const PostgrestException(message: 'no such draft', code: DkCode.dko01, details: 'set_unknown');
    }
    if (held.revision != revision) {
      throw PostgrestException(message: 'the draft changed', code: DkCode.dko05, details: '${held.revision}');
    }
    await _check(workspaceId, held.changes);
    _checkWays(held.changes);
    final revisions = <String, int>{};
    final kept = <String, KeptSession>{};
    final moved = <String, KeptSession>{};
    final calledOff = <String, KeptSession>{};
    final staying = <ClassStays>{};
    for (final change in held.changes) {
      // #3636 (1167) -- the booked classes it touches: kept, moved with their people, or cancelled for them
      final touched = await _keptBy(workspaceId, change);
      final left = change is EntryPlanned ? await _saveEntry(workspaceId, change, revisions) : const <ClassStays>[];
      staying.addAll(left);
      for (final k in touched) {
        if (left.any((one) => one.sessionId == k.sessionId)) continue;
        switch (change.booked) {
          case BookedAnswer.keep:
            kept[k.sessionId] ??= k;
          case BookedAnswer.move:
            moved[k.sessionId] = k;
          case BookedAnswer.cancel:
            calledOff[k.sessionId] = k;
            _timetable.letGo(k.sessionId);
        }
      }
      if (change case DatePlanned(:final entryId, :final expectedRevision, :final recurrenceDate, :final change)) {
        revisions[entryId] = await _timetable.saveDate(
          workspaceId,
          entryId,
          expectedRevision: revisions[entryId] ?? expectedRevision,
          recurrenceDate: recurrenceDate,
          change: change,
        );
      }
    }
    _close(workspaceId, id);
    List<KeptSession> ordered(Iterable<KeptSession> s) => s.toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return _published[requestId] = PlanPublished(
      applied: held.changes.length,
      kept: ordered(kept.values.where((k) => !moved.containsKey(k.sessionId) && !calledOff.containsKey(k.sessionId))),
      moved: ordered(moved.values.where((k) => !calledOff.containsKey(k.sessionId))),
      calledOff: ordered(calledOff.values),
      // one that a later change moved or called off does not stay
      staying: [
        for (final one in staying)
          if (one.sessionId case final id when id == null ||
              !moved.containsKey(id) && !calledOff.containsKey(id) && _stands(id))
            one,
      ]..sort((a, b) => a.startsAt.compareTo(b.startsAt)),
      notified: _notifies(workspaceId),
    );
  }

  /// Applies [change] over the revision an earlier change of the draft left; the classes it leaves as they are.
  Future<List<ClassStays>> _saveEntry(String workspaceId, EntryPlanned change, Map<String, int> revisions) async {
    final EntryPlanned(:entry, :entryId, :expectedRevision, :from) = change;
    if (entryId != null && from != null) _timetable.holdBefore(workspaceId, entryId, from);
    final saved = await _timetable.saveEntry(
      workspaceId,
      entry,
      id: entryId,
      expectedRevision: entryId == null ? null : revisions[entryId] ?? expectedRevision,
    );
    revisions[saved.entryId] = saved.revision;
    return saved.staying;
  }

  /// Whether the session [id] (`<entry>@<date>`) still is kept as it was.
  bool _stands(String id) {
    final at = id.lastIndexOf('@');
    return _timetable.standingOf(id.substring(0, at))[DateTime.parse(id.substring(at + 1))] != null;
  }

  /// The booked sessions [change] leaves as they are, read before it is applied.
  Future<List<KeptSession>> _keptBy(String workspaceId, PlanChange change) async => switch (change) {
    EntryPlanned(entryId: final id?, :final from) => await _timetable.bookedOf(workspaceId, id, from: from),
    EntryPlanned() => const [],
    DatePlanned(:final entryId, :final recurrenceDate) when await _touchesPeople(workspaceId, change) =>
      await _timetable.bookedOf(workspaceId, entryId, on: recurrenceDate),
    DatePlanned() => const [],
  };

  /// Whether [planned] changes something for the people booked on its date: other places or other people beside the lead
  /// apply to a booked date too, and keep nothing back.
  Future<bool> _touchesPeople(String workspaceId, DatePlanned planned) async {
    final entry = (await _timetable.entries(workspaceId)).where((e) => e.id == planned.entryId).firstOrNull;
    if (entry == null) return true;
    final date = planned.recurrenceDate;
    return dateTouchesPeople(
      planned.change,
      entry: entry.draft,
      recurrenceDate: date,
      now: DateStand.of(entry.draft, date, _timetable.dateChangesOf(entry.id)[date]),
    );
  }

  /// Every change checked before any is applied: its entry at the revision it was planned on (or the one an earlier
  /// change of the draft leaves), its shape within the table's bounds. A refusal names the change (hint item:n).
  Future<void> _check(String workspaceId, List<PlanChange> changes) async {
    final entries = {for (final e in await _timetable.entries(workspaceId)) e.id: e};
    for (final (i, change) in changes.indexed) {
      final hint = 'item:${i + 1}';
      if (change case EntryPlanned(:final entry) when timetableProblems(entry, roomNeeded: false).isNotEmpty) {
        throw PostgrestException(message: 'check: timetable_entry', code: DkCode.dko01, details: 'item_malformed', hint: hint);
      }
      // #3636 (1167) -- a class taken off the timetable cannot move with its people
      if (change.booked == BookedAnswer.move && change.removes && (await _keptBy(workspaceId, change)).isNotEmpty) {
        throw PostgrestException(message: 'booked class removed', code: DkCode.dko06, details: 'booked_move_removed', hint: hint);
      }
      if (change case DatePlanned(:final entryId, :final recurrenceDate, change: final date)) {
        final as = changes.take(i).whereType<EntryPlanned>().where((c) => c.entryId == entryId).lastOrNull?.entry;
        final refused = switch (entries[entryId]) {
          final entry? => _timetable.dateRefusal(entry, recurrenceDate, date, as: as),
          null => null,
        };
        if (refused != null) {
          throw PostgrestException(message: 'the hour is over', code: DkCode.dko01, details: refused, hint: hint);
        }
      }
      final entryId = change.entryId;
      // a second change to an entry is planned on the revision the first leaves, as the server applies it
      if (entryId == null || _earlier(changes, i, entryId) > 0) continue;
      final expected = switch (change) {
        EntryPlanned(:final expectedRevision) => expectedRevision,
        DatePlanned(:final expectedRevision) => expectedRevision,
      };
      final held = entries[entryId]?.revision;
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
