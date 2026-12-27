// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- where a person's holdings are read, and what "What I hold" reads. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart' show selectedWorkspaceClientProvider;
import '../data/supabase_session_holdings.dart';
import '../domain/session_holdings.dart';

export '../data/in_memory_session_holdings.dart' show InMemorySessionHoldings;
export '../domain/session_holdings.dart';
export '../domain/session_products.dart' show SessionProductKind, SessionQuotaPeriod; // the words a holding is read in

/// Where holdings are read. The Demo overrides it.
final sessionHoldingsPortProvider = Provider<SessionHoldingsPort>(
  (ref) => SupabaseSessionHoldings(ref.watch(selectedWorkspaceClientProvider)),
);

/// What a member holds in a business.
final memberSessionHoldingsProvider = FutureProvider.autoDispose
    .family<SessionHoldings, ({String workspaceId, String memberId})>(
      (ref, key) => ref.watch(sessionHoldingsPortProvider).holdingsOf(key.workspaceId, key.memberId),
      name: 'memberSessionHoldingsProvider',
    );
