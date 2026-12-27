// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hire of rooms: the port, whether a room is hired out here, what a reservation would cost, the price kept with one,
// and the customer each practitioner is invoiced as. The Demo overrides the port.
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../money/providers/money_providers.dart' show invoiceQueriesProvider;
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../../workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider, myPermissionsProvider;
import '../application/session_room_hire_commands.dart';
import '../data/supabase_session_room_hire.dart';
import '../domain/session_resources.dart' show SessionRoom;
import '../domain/session_room_hire.dart';

/// Where the prices of the rooms hired are read. The Demo overrides it.
final sessionRoomHirePortProvider = Provider<SessionRoomHirePort>(
  (ref) => SupabaseSessionRoomHire(ref.watch(selectedWorkspaceClientProvider)),
);

/// The commands on the hire of rooms. One for the app's life: it keeps the request ids still without an answer.
final sessionRoomHireCommandsProvider = Provider<SessionRoomHireCommands>(
  (ref) => SessionRoomHireCommands(
    port: () => ref.read(sessionRoomHirePortProvider),
    queries: () => ref.read(invoiceQueriesProvider),
  ),
);

/// Whether practitioners pay for the rooms they reserve for their own work in the business the app works in.
final roomsHiredOutProvider = Provider<bool>(
  (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionRoomHire),
);

/// Whether the caller finds the hired rooms to invoice them: rooms are hired out here and they issue invoices. The server
/// names them those rooms and no other.
final invoicesRoomHireProvider = Provider<bool>(
  (ref) => ref.watch(roomsHiredOutProvider) && ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices),
);

/// What a reservation would cost. A refusal is an answer, not a failure to try again: it is said at once.
final roomHireQuoteProvider = FutureProvider.autoDispose.family<RoomHireQuote, RoomHireAsk>(
  (ref, ask) => ref.watch(sessionRoomHirePortProvider).quote(ask),
  retry: (_, _) => null,
  name: 'roomHireQuoteProvider',
);

/// The price kept with a reservation, for its practitioner and for finance.
final roomHireRecordProvider =
    FutureProvider.autoDispose.family<RoomHireRecord, ({String workspaceId, String reservationId})>(
      (ref, of) => ref.watch(sessionRoomHirePortProvider).record(of.workspaceId, of.reservationId),
      retry: (_, _) => null,
      name: 'roomHireRecordProvider',
    );

/// The customer each practitioner of the business is invoiced as: member ids by practitioner id.
final roomHireCustomersProvider = FutureProvider.autoDispose.family<Map<String, String>, String>(
  (ref, workspaceId) => ref.watch(sessionRoomHirePortProvider).customers(workspaceId),
  retry: (_, _) => null,
  name: 'roomHireCustomersProvider',
);

/// Opens the rate card of a room.
typedef OpenRoomRateCard = Future<void> Function(BuildContext context, WidgetRef ref, String workspaceId, SessionRoom room);

/// How a room's rate card is opened: the rate cards' own task, which the app puts here for whoever prices the rooms. Null
/// for everyone else, and the rooms then offer no prices.
final openRoomRateCardProvider = Provider<OpenRoomRateCard?>((ref) => null);
