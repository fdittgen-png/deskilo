// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a hand on the calendar of classes, the form of a date and the form of a new class do: each leaves another draft,
// kept on the server before it is drawn as standing, and each can be taken back for as long as nobody else planned on.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../core/codes/dk_code.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/time/clock.dart';
import '../../core/trace/trace_logger.dart';
import '../../core/ui/board/board_zones.dart';
import '../../features/sessions/domain/class_in_hand.dart';
import '../../features/sessions/domain/class_plan.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_date_statement.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/presentation/class_rows.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import 'class_date_form.dart';
import 'class_edits.dart';
import 'class_entries.dart';
import 'class_how_far.dart';
import 'class_moves.dart';
import 'class_reads.dart';
import 'class_words.dart';

/// What the board drew last: its plan, what its rows stand for, and how long a class is that was tapped and not drawn.
typedef DrawnClasses = ({ClassPlan? plan, String? rows, int usualMinutes});

class ClassEditing {
  ClassEditing(this._ref, {required this.workspaceId, required this.reads, required this.drawn});

  final WidgetRef _ref;
  final String workspaceId;

  /// The reads of the weeks in sight.
  final ClassReads Function() reads;
  final DrawnClasses Function() drawn;

  /// Each change is made on the draft the one before it left.
  late final board = BoardEditing<ClassEntry>(apply: inTurn(_change), rules: [withinRights, notInThePast, _judge]);

  /// For each step back the board keeps: the draft it leads to, and the one it leads back from.
  final _steps = Expando<({List<PlanChange> from, List<PlanChange> to})>();

  BuildContext get _context => _ref.context;
  SessionChangeSet? get _draft => _ref.read(sessionPlanDraftProvider(workspaceId)).value;
  DateTime get _now => _ref.read(clockProvider).now();

  void dispose() => board.dispose();

  Verdict _judge(BoardChange<ClassEntry> change, BoardFacts<ClassEntry> facts) => switch (drawn()) {
    (:final plan?, :final rows, usualMinutes: _) => judgeClass(change, _context.l10n, plan.ground, rows: rows),
    _ => const Fits(),
  };

  Future<ChangeResult<ClassEntry>> _change(BoardChange<ClassEntry> change) async {
    if (!_context.mounted) return const Declined();
    final l10n = _context.l10n, seen = _draft, held = seen?.changes ?? const <PlanChange>[];
    final step = _steps[change], given = change.item?.data;
    final List<PlanChange>? next;
    if (step != null) {
      // somebody planned on meanwhile: what they did is not thrown away
      if (!samePlan(held, step.from)) {
        return Refused(words: planRefusalWords(l10n, const PublishRefusal(code: DkCode.dko05)));
      }
      next = step.to;
    } else if (given is GivenClass) {
      next = await _nextOf(given.session, change.after);
    } else {
      final undo = await _new(_drawnAt(change.after!));
      return undo == null ? const Declined() : Applied(undo: undo);
    }
    if (next == null || !_context.mounted || samePlan(next, held)) return const Declined();
    final refused = await _keep(seen, next);
    return refused == null
        ? Applied(
            undo: _wayBack(change.inverse, from: next, to: held),
          )
        : Refused(words: refused);
  }

  /// The draft with [session] put down at [after], or called off without one; null when the person thinks again.
  Future<List<PlanChange>?> _nextOf(PlannedSession session, Placement? after) async {
    final plan = reads().plan(_ref.read), hand = plan == null ? null : _handOf(plan, session);
    if (plan == null || hand == null) return null;
    final words = ClassWords.at(_context, plan.ground.facts);
    if (after == null) return await askCallOff(_context, hand, words) ? hand.off() : null;
    return askHowFar(
      _context,
      hand,
      classAtPlacement(session, after, rows: drawn().rows, zone: plan.ground.zone),
      words,
    );
  }

  /// [session] as [plan] has it by now; null once it is gone.
  static ClassInHand? _handOf(ClassPlan plan, PlannedSession session) =>
      switch (plan.ground.ahead.where((known) => known.session.id == session.id).firstOrNull) {
        final known? => ClassInHand(
          known,
          published: plan.published.where((published) => published.id == session.id).firstOrNull,
          held: plan.draft?.changes ?? const [],
          facts: plan.ground.facts,
        ),
        null => null,
      };

  /// Puts [next] in place of the draft [seen] and waits until it is read again. Why not in words, or null.
  Future<String?> _keep(SessionChangeSet? seen, List<PlanChange> next) async {
    final refused = await ClassEdits.keep(_ref, _context.l10n, workspaceId, seen, next);
    await _draftNow();
    return refused;
  }

  Future<List<PlanChange>> _draftNow() async {
    if (!_context.mounted) return const [];
    try {
      return (await _ref.read(sessionPlanDraftProvider(workspaceId).future))?.changes ?? const [];
    } on Object catch (e, st) {
      // said above the board, with a way to try again
      TraceLogger.instance.warn('sessions', 'the draft could not be read again', error: e, stackTrace: st);
      return const [];
    }
  }

  /// Remembers which draft [back] leads to, while the draft still is [from].
  BoardChange<ClassEntry> _wayBack(
    BoardChange<ClassEntry> back, {
    required List<PlanChange> from,
    required List<PlanChange> to,
  }) {
    _steps[back] = (from: from, to: to);
    return back;
  }

  Placement _placementOf(DateStand at, Duration length) {
    final start = classInstantOf(at, reads().zone.calendar);
    return Placement(start: start, end: start.add(length));
  }

  /// Opens the form of [session]; false where there is nothing to change: it began, or it is no date of the timetable.
  /// With [roster] the form leads to its people.
  Future<bool> open(PlannedSession session, {required bool roster}) async {
    final plan = reads().plan(_ref.read), hand = plan == null ? null : _handOf(plan, session);
    if (plan == null || !plan.editable || hand == null || !hand.canChange || !session.startsAt.isAfter(_now)) {
      return false;
    }
    await openClassDate(
      _context,
      workspaceId: workspaceId,
      hand: hand,
      ground: plan.ground,
      roster: roster && !session.state.isOff,
      save: (next, at) async {
        final refused = await _keep(plan.draft, next);
        if (refused != null || !_context.mounted) return refused;
        final length = session.endsAt.difference(session.startsAt);
        final back = BoardChange<ClassEntry>(
          before: at == null ? null : _placementOf(at, length),
          after: Placement(start: session.startsAt, end: session.endsAt),
        );
        board.session.made(_wayBack(back, from: next, to: hand.held));
        return null;
      },
    );
    return true;
  }

  /// The form of a new class on [day], or on the first day to come after it.
  Future<void> add(Day day) async {
    final today = reads().zone.wallOf(_now).day;
    final undo = await _new((
      day: (day < today ? today : day).date,
      minute: null,
      minutes: null,
      roomId: null,
      practitionerId: null,
      until: null,
    ));
    if (undo != null && _context.mounted) board.session.made(undo);
  }

  /// What a free time drawn at [placement] says of the class to be.
  NewClassAt _drawnAt(Placement placement) {
    final wall = reads().zone.wallOf(placement.start), minutes = placement.length.inMinutes;
    final (plan: _, :rows, :usualMinutes) = drawn();
    return (
      day: wall.day.date,
      minute: placement.allDay ? null : wall.minute,
      // a tap says when a class begins; how long it takes, the class knows itself
      minutes: placement.allDay || minutes == usualMinutes ? null : minutes,
      roomId: rows == PlanColumnSource.rooms.wire && placement.resourceId != onlineRow ? placement.resourceId : null,
      practitionerId: rows == PlanColumnSource.practitioners.wire ? placement.resourceId : null,
      until: null,
    );
  }

  /// The form of a new class. The way back from it, or null when there is no new class.
  Future<BoardChange<ClassEntry>?> _new(NewClassAt at) async {
    final held = _draft?.changes ?? const <PlanChange>[];
    if (!await ClassEdits.newClass(_context, _ref, workspaceId, at)) return null;
    final now = await _draftNow();
    final entry = switch (now.lastOrNull) {
      EntryPlanned(entryId: null, :final entry) => entry,
      _ => null,
    };
    final first = entry == null ? null : firstDateOf(entry);
    if (entry == null || first == null || !_context.mounted) return null;
    final placement = _placementOf(DateStand.of(entry, first, null), Duration(minutes: entry.durationMinutes));
    return _wayBack(
      BoardChange(before: placement),
      from: now,
      to: held,
    );
  }
}
