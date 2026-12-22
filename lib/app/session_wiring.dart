// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- what the sessions feature reads from the rest of the app: the places a class room may be, the same list (each
// level, then its rooms, desks and seats, named by their path) a seat display chooses from. #5254 -- and who owns the
// roster's queued commands.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/providers/till_providers.dart' show tillBoardPlacesProvider;
import '../features/reservations/data/supabase_place_class_spans.dart';
import '../features/reservations/providers/reservation_providers.dart' show placeClassSpansReaderProvider;
import '../features/sessions/domain/roster_outbox.dart';
import '../features/sessions/providers/session_providers.dart'
    show sessionPlanReaderProvider, sessionRoomPlacesProvider, sessionRoomsProvider;
import '../features/sessions/providers/session_room_reservation_providers.dart' show planClassInRoomProvider;
import '../features/sessions/providers/session_roster_providers.dart' show rosterOutboxOwnerProvider;
import '../features/workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../features/workspace/providers/workspace_providers.dart' show currentAccountIdProvider;
import 'desk_planner/planner_room_holds.dart' show planClassInHeldRoom;
import 'plan_place_class_spans.dart';

/// The places a class room may be, from the business's floor plan.
final Override sessionRoomPlacesFromApp =
    sessionRoomPlacesProvider.overrideWith((ref) => ref.watch(tillBoardPlacesProvider.future));

/// #4690 1b -- the classes that hold placed rooms, read from the business's server.
final Override placeClassSpansFromApp = placeClassSpansReaderProvider.overrideWith(
  (ref) => SupabasePlaceClassSpans(ref.watch(selectedWorkspaceClientProvider)),
);

/// #4690 1b -- the Demo's classes on placed rooms, made from its own timetable and rooms (the app reads the server).
final Override placeClassSpansFromDemo = placeClassSpansReaderProvider.overrideWith(
  (ref) => PlanPlaceClassSpans(
    sessions: (ws, from, to) => ref.read(sessionPlanReaderProvider).sessions(ws, from: from, to: to),
    rooms: (ws) => ref.read(sessionRoomsProvider(ws).future),
  ),
);

/// A class planned inside a room's reservation: the planner's own form, its draft and its Publish.
final Override planClassInRoomFromApp = planClassInRoomProvider.overrideWithValue(planClassInHeldRoom);

/// #5254 -- the owner of the roster's queued commands: the host of the business's installation and the signed-in
/// account. Another account, installation or business never sends them.
final Override rosterOutboxOwnerFromApp = rosterOutboxOwnerProvider.overrideWith((ref) {
  final installation = Uri.parse(ref.watch(selectedWorkspaceClientProvider).rest.url).host;
  final account = ref.watch(currentAccountIdProvider);
  return (workspaceId) => account == null
      ? null
      : RosterOutboxOwner(installation: installation, account: account, workspaceId: workspaceId);
});
