// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Room reservations: the port and its commands, the rooms held on the days a page shows, whom the caller may reserve for,
// and which rooms are free at a time. The Demo overrides the port.
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/operation_context_providers.dart'
    show selectedWorkspaceClientProvider, workspaceContextProvider;
import '../../workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider, myPermissionsProvider;
import '../application/session_room_reservation_commands.dart';
import '../data/supabase_session_room_reservations.dart';
import '../domain/session_room_reservations.dart';

/// Where rooms are reserved. The Demo overrides it.
final sessionRoomReservationPortProvider = Provider<SessionRoomReservationPort>(
  (ref) => SupabaseSessionRoomReservations(ref.watch(selectedWorkspaceClientProvider)),
);

/// The commands on room reservations: one per port, so a lost answer is recovered with the same request id.
final sessionRoomReservationCommandsProvider = Provider<SessionRoomReservationCommands>(
  (ref) => SessionRoomReservationCommands(ref.watch(sessionRoomReservationPortProvider)),
);

/// Whether the caller may reserve a room, or move a reservation, in the business the app works in: the feature is on and
/// they hold the right for themselves or for anyone. Cancelling needs neither.
final mayReserveRoomsProvider = Provider<bool>((ref) {
  if (!ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionRoomReservations)) return false;
  final held = ref.watch(myPermissionsProvider);
  return held.contains(WorkspacePermission.reserveRooms) || held.contains(WorkspacePermission.manageServices);
});

/// Whether the caller may reserve rooms as a practitioner in the business the app works in: the feature is on and they
/// hold the right for themselves. They are then offered their own rooms, whatever else of the studio they read.
final mayReserveOwnRoomsProvider = Provider<bool>(
  (ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionRoomReservations) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.reserveRooms),
);

/// The business days, the last one excluded, whose holds a page shows.
typedef RoomHoldDays = ({String workspaceId, DateTime from, DateTime to});

/// The rooms held on those days, from midnight to midnight on the business's clock, in the order they start. Read also
/// while the feature is off: what is reserved then still takes its room and can still be cancelled.
final sessionRoomHoldsProvider = FutureProvider.autoDispose.family<List<RoomHold>, RoomHoldDays>((ref, days) async {
  final port = ref.watch(sessionRoomReservationPortProvider);
  final calendar = await ref.watch(workspaceContextProvider.selectAsync((c) => c?.calendar));
  DateTime midnight(DateTime d) => calendar?.at(d.year, d.month, d.day) ?? DateTime(d.year, d.month, d.day);
  final holds = await port.holds(days.workspaceId, from: midnight(days.from), to: midnight(days.to));
  return [...holds]..sort((a, b) => a.heldFrom.compareTo(b.heldFrom));
});

/// Whom the caller may reserve for in the business.
final roomReserveOptionsProvider = FutureProvider.autoDispose.family<RoomReserveOptions, String>(
  (ref, workspaceId) => ref.watch(sessionRoomReservationPortProvider).options(workspaceId),
);

/// Every room at the time asked about: free, or why not.
final roomAvailabilityProvider = FutureProvider.autoDispose.family<List<RoomAvailability>, RoomCheck>(
  (ref, check) => ref.watch(sessionRoomReservationPortProvider).rooms(check),
);

/// Opens the class form with the room, the day, the time and the teacher of a reservation filled in.
typedef PlanClassInRoom = Future<void> Function(BuildContext context, WidgetRef ref, String workspaceId, RoomHold hold);

/// How a class is planned inside a reservation: the planner's own form, which the app puts here. Null where there is no
/// planner, and the reservation then offers no class.
final planClassInRoomProvider = Provider<PlanClassInRoom?>((ref) => null);
