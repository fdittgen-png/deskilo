// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 1b -- the classes on placed rooms, made from a business's own plan of sessions and its rooms: the Demo's
// floor plan shows its Studio taken by the class the way the app reads it from the server (place_class_spans). A
// class that does not take place holds nothing; a room without a place holds nothing. The Demo's sessions carry no
// buffers, so the span is the class's own hours.
import '../core/places/place_class_span.dart';
import '../features/sessions/domain/session_plan.dart';
import '../features/sessions/domain/session_resources.dart';

class PlanPlaceClassSpans implements PlaceClassSpansReader {
  const PlanPlaceClassSpans({required this.sessions, required this.rooms});

  /// The sessions of [workspaceId] in [from, to).
  final Future<List<PlannedSession>> Function(
    String workspaceId,
    DateTime from,
    DateTime to,
  )
  sessions;

  /// The rooms of [workspaceId], with their places.
  final Future<List<SessionRoom>> Function(String workspaceId) rooms;

  @override
  Future<List<PlaceClassSpan>> spans(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async {
    final placed = {for (final r in await rooms(workspaceId)) r.id: ?r.place};
    return [
      for (final s in await sessions(workspaceId, from, to))
        if (placed[s.roomId] case final p? when !s.state.isOff)
          PlaceClassSpan(
            placeKind: PlaceKind.of(p.kind),
            placeId: p.id,
            startsAt: s.startsAt,
            endsAt: s.endsAt,
            title: s.serviceName,
          ),
    ];
  }
}
