// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the calendar of classes reads for the weeks in sight, made into one plan: the classes as they will be once the draft
// is published, and what else takes a room or a teacher. The board draws the plan and a hand is judged by it. What was read
// stays while it is read again and after a read that failed; what the server refuses goes, and names go while the app is
// filmed until the invented ones are there.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:schedule_board/schedule_board.dart';

import '../../core/state/keeps_shown_people.dart';
import '../../core/state/kept_unless_refused.dart';
import '../../core/state/reads.dart';
import '../../core/state/settled_value.dart';
import '../../core/ui/board/board_zones.dart';
import '../../features/money/domain/service_item.dart';
import '../../features/money/providers/money_providers.dart' show allServicesProvider;
import '../../features/sessions/domain/class_plan.dart';
import '../../features/sessions/domain/room_booked_span.dart';
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_plan.dart';
import '../../features/sessions/domain/session_room_reservations.dart';
import '../../features/sessions/providers/session_plan_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/sessions/providers/session_room_reservation_providers.dart';
import 'class_moves.dart';

/// How a provider is read: a build watches it, a change asks once more.
typedef ReadOf = T Function<T>(ProviderListenable<T> provider);

/// The classes as published, the draft over them, and what both come to.
typedef ClassPlan = ({
  List<PlannedSession> published,
  SessionChangeSet? draft,
  ClassGround ground,

  /// Whether the timetable and the draft are read; until they are, nothing is changed.
  bool editable,
});

@immutable
class ClassReads {
  const ClassReads({required this.workspaceId, required this.weeks, required this.zone, required this.now});

  final String workspaceId;
  final DayRange weeks;
  final BusinessZone zone;
  final DateTime now;

  /// The weeks as the instants they span, and as dates.
  ({String workspaceId, DateTime from, DateTime to}) get _instants =>
      (workspaceId: workspaceId, from: zone.instantOf(weeks.first, 0), to: zone.instantOf(weeks.last + 1, 0));
  ({String workspaceId, DateTime from, DateTime to}) get _dates =>
      (workspaceId: workspaceId, from: weeks.first.date, to: (weeks.last + 1).date);

  AsyncValue<List<PlannedSession>> _published(ReadOf read) =>
      keptUnlessRefused(read(sessionPlanWeekProvider(_instants)));
  AsyncValue<List<SessionRoom>> _rooms(ReadOf read) => keptUnlessRefused(read(sessionRoomsProvider(workspaceId)));
  AsyncValue<List<SessionPractitioner>> _teachers(ReadOf read) =>
      read(sessionPractitionersProvider(workspaceId)).shownRead(keep: read(keepsShownPeopleProvider));
  AsyncValue<List<TimetableEntry>> _timetable(ReadOf read) =>
      keptUnlessRefused(read(sessionTimetableProvider(workspaceId)));
  AsyncValue<SessionChangeSet?> _draft(ReadOf read) => keptUnlessRefused(read(sessionPlanDraftProvider(workspaceId)));
  AsyncValue<List<RoomHold>> _holds(ReadOf read) =>
      read(sessionRoomHoldsProvider(_dates)).shownRead(keep: read(keepsShownPeopleProvider));

  /// Null until the classes, the rooms and the teachers are read.
  ClassPlan? plan(ReadOf read) {
    final published = _published(read).value, rooms = _rooms(read).value, teachers = _teachers(read).value;
    if (published == null || rooms == null || teachers == null) return null;
    final timetable = _timetable(read), draft = _draft(read);
    // nothing is changed until the timetable is read
    final entries = timetable.value ?? const <TimetableEntry>[]; // empty-ok: [state] says when it could not be read
    final services = read(allServicesProvider).value ?? const <ServiceItem>[]; // empty-ok: a name shows once it is read
    final facts = (
      entries: {for (final entry in entries) entry.id: entry},
      services: {for (final service in services) service.id: service.name},
      capacities: {for (final room in rooms) room.id: room.capacity},
      from: weeks.first.date,
      last: weeks.last.date,
      today: zone.calendar.dateOf(now),
      calendar: zone.calendar,
    );
    return (
      published: published,
      draft: draft.value,
      ground: (
        facts: facts,
        zone: zone,
        ahead: classesAhead(published, draft.value?.changes ?? const [], facts),
        holds: _holds(read).value ?? const <RoomHold>[], // empty-ok: [state] says when they could not be read
        // shown once read, and never to whoever may not read them
        booked: read(roomBookedSpansProvider(_instants)).value ?? const <RoomBookedSpan>[], // empty-ok: a mark only
        practitioners: teachers,
        rooms: rooms,
      ),
      editable: timetable.hasValue && draft.hasValue,
    );
  }

  /// How the reads a plan is made of stand, as one: the first that failed, or on their way. When the rooms are booked as
  /// places is not among them, since not everybody who plans classes may read it.
  AsyncValue<Object?> state(ReadOf read) =>
      asOneRead([_published(read), _rooms(read), _teachers(read), _timetable(read), _draft(read), _holds(read)]);

  /// Reads again what could not be read or, where nothing failed, everything.
  void again(WidgetRef ref) => repeatReads(ref, [
    sessionPlanWeekProvider(_instants),
    sessionRoomsProvider(workspaceId),
    sessionPractitionersProvider(workspaceId),
    sessionTimetableProvider(workspaceId),
    sessionPlanDraftProvider(workspaceId),
    sessionRoomHoldsProvider(_dates),
  ]);
}
