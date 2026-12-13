// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../features/plan/domain/floor_plan.dart';
import '../../features/plan/domain/level.dart';
import '../../features/plan/providers/plan_focus_controller.dart';
import '../../features/reservations/presentation/place_relationship.dart';
import '../../features/sessions/domain/session_resources.dart';

/// The places and rooms of the day by id: their names, the place each sits in, and where the plan opens on it.
class ResourceAgendaPlaces {
  final parent = <String, String>{};
  final names = <String, String>{};
  final focus = <String, PlanFocus>{};

  void addLevel(Level level, FloorPlan? floor, DateTime at) {
    names[level.id] = level.name;
    focus[level.id] = PlanFocus(levelId: level.id, wholeLevel: true, at: at);
    if (floor == null) return;
    for (final o in floor.offices) {
      names[o.id] = o.name;
      parent[o.id] = level.id;
      focus[o.id] = PlanFocus(levelId: level.id, officeId: o.id, at: at);
    }
    for (final d in floor.desks) {
      names[d.id] = d.name;
      parent[d.id] = d.officeId;
      focus[d.id] = PlanFocus(levelId: level.id, deskId: d.id, at: at);
    }
    for (final s in floor.seats) {
      names[s.id] = s.name;
      parent[s.id] = s.deskId;
      focus[s.id] = PlanFocus(levelId: level.id, seatId: s.id, at: at);
    }
  }

  void addRoom(SessionRoom room) {
    names[room.id] = room.name;
    final place = room.place?.id;
    if (place != null) parent[room.id] = place;
  }

  /// Where the plan opens for [id]: its own place, or the place its room sits in.
  PlanFocus? target(String? id) => focus[id] ?? focus[parent[id]];

  /// The place the hub reserves for [id]: itself when the plan holds it, else the place its room sits in.
  String? reserved(String id) => focus.containsKey(id) ? id : parent[id];

  /// Whether [place] is the chosen [id], inside it or around it (a room counts as the place it sits in).
  bool matches(String? id, String? place) =>
      relatedPlace(parent, id, place) ||
      relatedPlace(
        parent,
        id != null && !focus.containsKey(id) && parent.containsKey(id)
            ? parent[id]
            : id,
        place,
      );

  /// [id]'s name after the name of the place it sits in.
  String label(String id) =>
      [if (names[parent[id]] != null) names[parent[id]], names[id]].join(' / ');
}
