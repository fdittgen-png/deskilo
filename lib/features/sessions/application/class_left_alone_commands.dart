// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Brings the planned times of a changed class along, when whoever changed it says yes. Everything is read again at each
// press, so a second press finds nothing left to do. The changes are published as one draft of the planner, apart from the
// draft somebody may be working on; a refused one is emptied and closed, so no draft is left that nobody knows of.
import 'dart:convert';

import '../../../core/ids/request_id.dart';
import '../../../core/time/workspace_calendar.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/class_left_alone.dart';
import '../domain/session_change_set.dart';
import '../domain/session_plan.dart';
import '../domain/session_resources.dart';
import '../domain/session_timetable.dart';
import 'session_plan_commands.dart';

/// What became of the times that were to follow: how many did; or the refusal; or [lost] when no answer came (the same
/// press again asks for the same publication). [stands]: the changes wait in the planner, where they can be taken out.
typedef ClassFollowed = ({int followed, PublishRefusal? refusal, bool lost, bool stands});

/// Reads what a changed class left alone, and brings it along.
class ClassLeftAloneCommands {
  ClassLeftAloneCommands({
    required this._sessions,
    required this._timetable,
    required this._resources,
    required this._drafts,
    required this._now,
    String Function() newId = newRequestId,
  }) : _plan = SessionPlanCommands(_drafts, newId: newId);

  final SessionPlanReader _sessions;
  final SessionTimetableRepository _timetable;
  final SessionResourceRepository _resources;
  final SessionChangeSetPort _drafts;
  final DateTime Function() _now;

  /// Publishes, and keeps the request id of a publication whose answer was lost.
  final SessionPlanCommands _plan;

  /// The draft whose publication lost its answer, with how many times it brings along.
  ({SessionChangeSet draft, int following})? _unanswered;

  /// A course goes on past the weeks the timetable is made for: its sessions, and the closed days it steps over.
  static const _weeksOfACourse = 53;

  /// The planned times to come that [change] left as they were, as the server answers now, with the rooms they could go to.
  Future<({ClassLeftAlone left, List<SessionRoom> rooms})> read(
    String workspaceId,
    ClassChange change,
    WorkspaceCalendar calendar, {
    String? roomId,
  }) async {
    final now = _now();
    final (entries, rooms, weeks) = await (
      _timetable.entries(workspaceId),
      _resources.rooms(workspaceId),
      _timetable.weeksAhead(workspaceId),
    ).wait;
    final courses = [
      for (final e in entries)
        if (e.serviceId == change.serviceId) ?e.course?.occurrences,
    ];
    final ahead = courses.fold(weeks, (most, sessions) => most > sessions + _weeksOfACourse ? most : sessions + _weeksOfACourse);
    final sessions = await _sessions.sessions(
      workspaceId,
      from: now,
      to: now.add(Duration(days: ahead * DateTime.daysPerWeek + 1)),
    );
    return (
      left: classLeftAlone(
        change,
        sessions: sessions,
        entries: entries,
        rooms: rooms,
        calendar: calendar,
        now: now,
        roomId: roomId,
      ),
      rooms: [
        if (change.roomKindNow != null)
          for (final r in change.roomsFor(rooms))
            if (!r.retired) r,
      ],
    );
  }

  /// Brings along what [change] left as it was and can follow, all of it or nothing.
  Future<ClassFollowed> follow(String workspaceId, ClassChange change, WorkspaceCalendar calendar, {String? roomId}) async {
    final waiting = _unanswered;
    if (waiting != null) return _publish(workspaceId, waiting.draft, waiting.following);
    final (:left, rooms: _) = await read(workspaceId, change, calendar, roomId: roomId);
    if (left.changes.isEmpty) return (followed: 0, refusal: null, lost: false, stands: false);
    return _publish(workspaceId, await _draftOf(workspaceId, left.changes), left.following);
  }

  /// [changes] as a draft of their own: the one that holds just them already, when the answer to its save was lost.
  Future<SessionChangeSet> _draftOf(String workspaceId, List<PlanChange> changes) async {
    String said(List<PlanChange> all) => jsonEncode([for (final c in all) c.toItem()]);
    final open = await _drafts.draft(workspaceId);
    return open != null && said(open.changes) == said(changes) ? open : await _drafts.save(workspaceId, changes);
  }

  /// Publishes [draft]; a refused one is taken back.
  Future<ClassFollowed> _publish(String workspaceId, SessionChangeSet draft, int following) async {
    final outcome = await _plan.publish(workspaceId, draft);
    _unanswered = outcome.lost ? (draft: draft, following: following) : null;
    return (
      followed: outcome.published == null ? 0 : following,
      refusal: outcome.refusal,
      lost: outcome.lost,
      stands: outcome.lost || (outcome.refusal != null && !await _takenBack(workspaceId, draft)),
    );
  }

  /// Empties [draft] and closes it, since the planner has no other end for a draft than its publication: an empty one
  /// changes nothing. False when that failed and the changes wait in the planner.
  Future<bool> _takenBack(String workspaceId, SessionChangeSet draft) async {
    try {
      final emptied = await _drafts.save(workspaceId, const [], id: draft.id, revision: draft.revision);
      // emptied, it changes nothing any more, whatever becomes of closing it
      final closed = await _plan.publish(workspaceId, emptied);
      return closed.published != null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'a refused change of a class stays in the planner', error: e, stackTrace: st);
      return false;
    }
  }
}
