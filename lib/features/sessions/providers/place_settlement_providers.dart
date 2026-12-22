// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where an open class place is settled, and the commands that do it.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../application/place_settle_commands.dart';
import '../data/in_memory_place_settlement.dart';
import '../data/in_memory_session_roster.dart';
import '../data/supabase_place_settlement.dart';
import '../domain/roster_payment.dart';
import 'session_roster_providers.dart';

/// Where a place is settled: the server, or in memory beside the Demo's rosters. Tests put a port of their own here.
@visibleForTesting
final placeSettlementPortProvider = Provider<PlaceSettlementPort>(
  (ref) => switch (ref.watch(sessionRosterPortProvider)) {
    final InMemorySessionRoster roster => InMemoryPlaceSettlement(roster),
    _ => SupabasePlaceSettlement(ref.watch(selectedWorkspaceClientProvider)),
  },
);

/// The commands that settle a place: one per port, so a lost answer is recovered with the same request id.
final placeSettleCommandsProvider = Provider<PlaceSettleCommands>(
  (ref) => PlaceSettleCommands(ref.watch(placeSettlementPortProvider)),
);
