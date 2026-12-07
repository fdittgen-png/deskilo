// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 1b -- when a class room placed on the floor plan is booked: its place, or a place above or below it, is
// reserved by someone. Times only: who booked, and which seat, stay on the server.
import 'package:meta/meta.dart';

@immutable
class RoomBookedSpan {
  const RoomBookedSpan({
    required this.roomId,
    required this.startsAt,
    required this.endsAt,
  });

  final String roomId;
  final DateTime startsAt;
  final DateTime endsAt;

  @override
  bool operator ==(Object other) =>
      other is RoomBookedSpan &&
      other.roomId == roomId &&
      other.startsAt == startsAt &&
      other.endsAt == endsAt;

  @override
  int get hashCode => Object.hash(roomId, startsAt, endsAt);
}

/// Where the planner reads when the business's placed rooms are booked, for whoever manages the services.
abstract interface class RoomBookedSpansReader {
  /// The booked spans in [from, to) of each placed room of [workspaceId].
  Future<List<RoomBookedSpan>> spans(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  });
}

/// No room is booked: a business without placed rooms, the Demo, the tests.
class NoRoomBookedSpans implements RoomBookedSpansReader {
  const NoRoomBookedSpans();

  @override
  Future<List<RoomBookedSpan>> spans(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async => const [];
}
