// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands on the calendar of classes: the classes as they will be once the draft is published, the rooms somebody
// holds or booked as a place, and, where the rows are the projects, their dated work.
import 'package:schedule_board/schedule_board.dart';

import '../../core/calendar/calendar_item.dart';
import '../../core/ui/board/board_preferences.dart' show CalendarColour;
import '../../features/sessions/domain/class_plan.dart';
import '../../features/sessions/domain/room_booked_span.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_resources.dart';
import '../../features/sessions/domain/session_room_reservations.dart';
import '../../features/sessions/domain/session_timetable.dart' show TimetableEntry;
import '../../features/sessions/presentation/class_rows.dart';
import '../../features/sessions/presentation/session_room_hold_words.dart';
import '../../l10n/app_localizations.dart';

sealed class ClassEntry {
  const ClassEntry();
}

/// A class, and the position in the draft of the change that made it so; null for one as published.
final class GivenClass extends ClassEntry {
  const GivenClass(this.session, {this.position});

  final PlannedSession session;
  final int? position;
}

/// A room reserved for somebody.
final class HeldRoom extends ClassEntry {
  const HeldRoom(this.hold);

  final RoomHold hold;
}

/// A room of the plan that is booked as a place: only its hours are known here.
final class TakenRoom extends ClassEntry {
  const TakenRoom(this.span);

  final RoomBookedSpan span;
}

/// A project's work with a date and an hour.
final class ProjectWork extends ClassEntry {
  const ProjectWork(this.item);

  final CalendarItem item;
}

/// What the rows stand for beside [PlanColumnSource], by its word in the address.
const String projectRows = 'projects';

/// The entries and the rows of the calendar of classes, made from what was read.
class ClassEntries {
  const ClassEntries({
    required this.l10n,
    required this.rows,
    required this.colour,
    required this.rooms,
    required this.practitioners,
    required this.now,
    required this.timetable,
    required this.editable,
  });

  final AppLocalizations l10n;

  /// What the rows stand for, null in a form without any.
  final String? rows;
  final CalendarColour colour;
  final List<SessionRoom> rooms;
  final List<SessionPractitioner> practitioners;
  final DateTime now;

  /// The classes of the timetable, whose dates may be taken in hand.
  final Map<String, TimetableEntry> timetable;

  /// Whether any may be: the timetable and the draft are read.
  final bool editable;

  PlanColumnSource? get _source => rows == null ? null : PlanColumnSource.of(rows);
  bool get _byRoom => _source == PlanColumnSource.rooms;
  bool get _byPractitioner => _source == PlanColumnSource.practitioners;

  String _roomName(String? id) =>
      id == null ? l10n.sessionPlannerOnline : rooms.where((room) => room.id == id).firstOrNull?.name ?? '';

  List<BoardItem<ClassEntry>> of({
    required List<ClassAhead> ahead,
    required List<RoomHold> holds,
    required List<RoomBookedSpan> booked,
  }) => [
    for (final known in ahead) _given(known),
    for (final hold in holds)
      // in the teachers' rows only a room held for one of them has a row to stand in
      if (!_byPractitioner || hold.details?.practitionerId != null) _held(hold),
    if (_byRoom)
      for (final span in booked) _taken(span),
  ];

  BoardItem<ClassEntry> _given(ClassAhead ahead) {
    final (:session, :position) = ahead;
    final off = session.state.isOff, room = _roomName(session.roomId);
    return BoardItem(
      id: session.id,
      title: session.serviceName,
      detail: [
        classLeaders(
          l10n,
          _source,
          practitioners: practitioners,
          leaders: session.leaders,
          practitionerId: session.practitionerId,
        ),
        if (!_byRoom) room,
        if (!off && session.capacity > 0) '${session.booked}/${session.capacity}',
      ].where((part) => part.isNotEmpty).join(' · '),
      placement: Placement(
        start: session.startsAt,
        end: session.endsAt,
        resourceId: classRowOf(_source, roomId: session.roomId, practitionerId: session.practitionerId),
      ),
      data: GivenClass(session, position: position),
      status: off
          ? ItemStatus.cancelled
          : position == null
          ? ItemStatus.confirmed
          : ItemStatus.waiting,
      statusWords: off ? '' : l10n.classNotPublished,
      tone: classTone(
        colour,
        serviceId: session.serviceId,
        practitionerId: session.practitionerId,
        roomId: session.roomId,
      ),
      acts: editable && !off && isDateOfTimetable(ahead, timetable) && session.startsAt.isAfter(now)
          ? const {ItemAct.move, ItemAct.reassign, ItemAct.remove}
          : const {},
    );
  }

  BoardItem<ClassEntry> _held(RoomHold hold) => BoardItem(
    id: 'hold-${hold.key}',
    title: _byRoom ? roomHoldTitle(l10n, hold) : hold.room,
    detail: [if (!_byRoom && !_byPractitioner) roomHoldTitle(l10n, hold), ...roomHoldLines(l10n, hold)].join(' · '),
    placement: Placement(
      start: hold.heldFrom,
      end: hold.heldUntil,
      resourceId: _byPractitioner ? hold.details?.practitionerId : hold.roomId,
    ),
    data: HeldRoom(hold),
    tone: CalendarGroup.bookings,
  );

  BoardItem<ClassEntry> _taken(RoomBookedSpan span) => BoardItem(
    id: 'booked-${span.roomId}-${span.startsAt.millisecondsSinceEpoch}',
    title: l10n.sessionPlannerRoomBooked,
    placement: Placement(start: span.startsAt, end: span.endsAt, resourceId: span.roomId),
    data: TakenRoom(span),
    tone: CalendarGroup.bookings,
  );

  /// The rooms or the teachers in use, and one no longer in use while a class of [ahead] still names it.
  List<BoardResource> resources(List<ClassAhead> ahead) => switch (_source) {
    final source? => classRows(
      l10n,
      source,
      rooms: rooms,
      practitioners: practitioners,
      named: [
        for (final (:session, position: _) in ahead)
          classRowOf(source, roomId: session.roomId, practitionerId: session.practitionerId),
      ],
    ),
    null => const [],
  };

  /// The dated work of the projects, each in the row of its own.
  static List<BoardItem<ClassEntry>> work(List<CalendarItem> items) => [
    for (final item in items)
      BoardItem(
        id: item.id,
        title: item.title,
        placement: Placement(start: item.at, end: item.until ?? item.at, resourceId: _projectOf(item)),
        data: ProjectWork(item),
        tone: _projectOf(item),
      ),
  ];

  static List<BoardResource> projects(List<CalendarItem> items) => [
    for (final MapEntry(:key, :value) in {
      // the work without a name of its own is called by its project already
      for (final item in items) ?_projectOf(item): item.body.isEmpty ? item.title : item.body,
    }.entries)
      BoardResource(id: key, title: value),
  ];

  static String? _projectOf(CalendarItem item) => switch (item.link) {
    ProjectLink(:final id) => id,
    _ => null,
  };
}
