// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- where a person's holdings are read, and what "What I hold" reads. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../../workspace/providers/workspace_core_providers.dart' show joinedRecordsProvider;
import '../data/supabase_session_holdings.dart';
import '../domain/session_holdings.dart';

export '../data/in_memory_session_holdings.dart' show InMemorySessionHoldings;
export '../domain/session_holdings.dart';
export '../domain/session_products.dart' show SessionProductKind, SessionQuotaPeriod; // the words a holding is read in

/// Where holdings are read. The Demo overrides it.
final sessionHoldingsPortProvider = Provider<SessionHoldingsPort>(
  (ref) => SupabaseSessionHoldings(ref.watch(selectedWorkspaceClientProvider)),
);

/// What a member holds in a business, with the used and ended ones that stayed on the records joined into theirs.
final memberSessionHoldingsProvider = FutureProvider.autoDispose
    .family<SessionHoldings, ({String workspaceId, String memberId})>(
      (ref, key) async {
        final port = ref.watch(sessionHoldingsPortProvider);
        final joined = await ref.watch(joinedRecordsProvider.future);
        final held = await Future.wait([
          for (final id in joined.recordsOf(key.memberId)) port.holdingsOf(key.workspaceId, id),
        ]);
        if (held.length == 1) return held.single;
        return SessionHoldings(
          // the order the server gives those of one record: the latest start first
          entitlements: [for (final one in held) ...one.entitlements]..sort((a, b) => b.validFrom.compareTo(a.validFrom)),
          subscriptions: [for (final one in held) ...one.subscriptions]..sort((a, b) => b.startDate.compareTo(a.startDate)),
        );
      },
      name: 'memberSessionHoldingsProvider',
    );
