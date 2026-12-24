// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the disposal of client records comes from: the selected business's server in the app, the memory in the Demo.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/time/clock.dart';
import '../features/members/data/in_memory_client_record_disposal.dart';
import '../features/members/data/supabase_client_record_disposal.dart';
import '../features/members/providers/client_record_disposal_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The live disposal, on the selected business's client (main.dart).
final Override clientRecordDisposalFromApp = clientRecordDisposalRepositoryProvider.overrideWith(
  (ref) => SupabaseClientRecordDisposal(ref.watch(selectedWorkspaceClientProvider)),
);

/// The Demo's disposal, under the server's rules; it finds no record until the Demo's records are given to it.
final Override clientRecordDisposalFromDemo = clientRecordDisposalRepositoryProvider.overrideWith(
  (ref) => InMemoryClientRecordDisposal(
    records: const NoDisposableRecords(),
    now: ref.read(clockProvider).now,
    timezoneOf: (_) => ref.read(currentWorkspaceProvider).value?.timezone,
  ),
);
