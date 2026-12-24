// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the calendar of classes is narrowed by: the class, who gives it and the room.
import 'package:flutter/foundation.dart';

import '../../core/ui/board/board_filters.dart';
import '../../features/sessions/domain/session_plan.dart' show PlanColumnSource;
import '../../features/sessions/domain/session_resources.dart';
import '../../features/sessions/presentation/class_rows.dart';
import '../../l10n/app_localizations.dart';
import 'class_entries.dart';

@immutable
class ClassFilter {
  const ClassFilter({this.serviceId, this.practitionerId, this.roomId});

  final String? serviceId;
  final String? practitionerId;

  /// A room, [onlineRow] or [noRoomRow].
  final String? roomId;

  ClassFilter withService(String? id) => ClassFilter(serviceId: id, practitionerId: practitionerId, roomId: roomId);
  ClassFilter withPractitioner(String? id) => ClassFilter(serviceId: serviceId, practitionerId: id, roomId: roomId);
  ClassFilter withRoom(String? id) => ClassFilter(serviceId: serviceId, practitionerId: practitionerId, roomId: id);

  bool keeps(ClassEntry entry) => switch (entry) {
    GivenClass(:final session, :final online) =>
      _is(serviceId, session.serviceId) &&
          // whoever leads it, not only its teacher
          (practitionerId == null || session.leaderIds.contains(practitionerId)) &&
          _is(roomId, roomRowOf(session.roomId, online: online)),
    // a room taken is no class: it stays while no class is asked for
    HeldRoom(:final hold) =>
      serviceId == null && _is(practitionerId, hold.details?.practitionerId) && _is(roomId, hold.roomId),
    TakenRoom(:final span) => serviceId == null && practitionerId == null && _is(roomId, span.roomId),
    ProjectWork() => true,
  };

  /// Whether the row [id] of a board whose rows stand for [rows] can still hold something.
  bool keepsRow(String? rows, String id) => switch (PlanColumnSource.of(rows)) {
    PlanColumnSource.rooms => _is(roomId, id),
    PlanColumnSource.practitioners => _is(practitionerId, id),
  };

  static bool _is(String? asked, String? value) => asked == null || asked == value;
}

/// The choices of [filter]; [services] are the names of the classes by their id.
List<BoardFilterChoice<ClassFilter>> classChoices(
  AppLocalizations l10n,
  ClassFilter filter, {
  required Map<String, String> services,
  required List<SessionPractitioner> practitioners,
  required List<SessionRoom> rooms,
}) => [
  BoardFilterChoice(
    'class',
    l10n.sessionTimetableService,
    services,
    chosen: filter.serviceId,
    choose: filter.withService,
  ),
  BoardFilterChoice(
    'practitioner',
    l10n.sessionTimetablePractitioner,
    {
      for (final practitioner in practitioners)
        if (!practitioner.retired) practitioner.id: practitioner.displayName,
    },
    chosen: filter.practitionerId,
    choose: filter.withPractitioner,
  ),
  BoardFilterChoice(
    'room',
    l10n.sessionTimetableRoom,
    {
      for (final room in rooms)
        if (!room.retired) room.id: room.name,
      for (final row in const [noRoomRow, onlineRow]) row: withoutRoomText(l10n, online: row == onlineRow),
    },
    chosen: filter.roomId,
    choose: filter.withRoom,
  ),
];
