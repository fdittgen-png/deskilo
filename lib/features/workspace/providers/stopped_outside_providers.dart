// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_stopped_outside.dart';
import '../domain/stopped_outside.dart';
import 'waiting_figures.dart' show hearChangesOf;
import 'workspace_providers.dart' show selectedWorkspaceClientProvider;

/// Where what stopped outside is read; the Demo and the tests give their own.
final stoppedOutsideRepositoryProvider = Provider<StoppedOutsideRepository>(
  (ref) => SupabaseStoppedOutside(ref.watch(selectedWorkspaceClientProvider)),
);

/// What waits in one source of a business.
final stoppedOutsideProvider = FutureProvider.autoDispose
    .family<List<StoppedOutside>, ({String workspaceId, StoppedSource source})>(
      (ref, key) {
        hearChangesOf(ref, key.source.name);
        return ref.watch(stoppedOutsideRepositoryProvider).of(key.workspaceId, key.source);
      },
      retry: (_, _) => null,
      name: 'stoppedOutsideProvider',
    );

/// The joined servers that refused a status message for good, for the operator.
final refusedStatusesProvider = FutureProvider.autoDispose<List<RefusedStatuses>>(
  (ref) => ref.watch(stoppedOutsideRepositoryProvider).refused(),
  retry: (_, _) => null,
  name: 'refusedStatusesProvider',
);

/// Sends the refused messages for one server again and reads the list anew.
final sendStatusesAgainProvider = Provider<Future<StatusesAgain> Function(String id)>(
  (ref) => (id) async {
    final said = await ref.read(stoppedOutsideRepositoryProvider).sendAgain(id);
    ref.invalidate(refusedStatusesProvider);
    return said;
  },
);

/// What the operators settled with other servers last, for the operator.
final settledStatusesProvider = FutureProvider.autoDispose<List<SettledStatuses>>(
  (ref) => ref.watch(stoppedOutsideRepositoryProvider).settled(),
  retry: (_, _) => null,
  name: 'settledStatusesProvider',
);

/// Records that messages were settled with the operator of the other server, and reads both lists anew.
final settleStatusesProvider = Provider<Future<int> Function(List<String> messages, String note)>(
  (ref) => (messages, note) async {
    final settled = await ref.read(stoppedOutsideRepositoryProvider).settle(messages, note);
    ref
      ..invalidate(refusedStatusesProvider)
      ..invalidate(settledStatusesProvider);
    return settled;
  },
);
