// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/counterpart_commands.dart';
import '../data/supabase_counterpart_repository.dart';
import '../domain/counterpart.dart';
import 'credit_providers.dart' show moneyClientProvider;

export 'link_limit_notice_providers.dart' show linkLimitNoticesOfLists, linkLimitNoticesProvider;

/// Where the shared orders of linked businesses are read and answered.
final counterpartRepositoryProvider = Provider<CounterpartRepository>(
  (ref) => SupabaseCounterpartRepository(ref.watch(moneyClientProvider)),
);

/// The commands on shared orders; they keep the requests that got no answer.
final counterpartCommandProvider = Provider<CounterpartCommands>(
  (ref) => CounterpartCommands(ref.watch(counterpartRepositoryProvider)),
);

/// The shared orders of a business; null on a server that knows none.
final counterpartsProvider = FutureProvider.autoDispose.family<List<Counterpart>?, String>(
  (ref, workspaceId) => ref.watch(counterpartRepositoryProvider).of(workspaceId),
  retry: (_, _) => null,
  name: 'counterpartsProvider',
);
