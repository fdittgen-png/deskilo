// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the disposal of client records and the holds on them come from in the app: the selected business's server. The
// Demo's stand beside its records (desk_members/demo_client_record_disposal.dart).
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/members/data/supabase_client_record_disposal.dart';
import '../features/members/data/supabase_client_record_holds.dart';
import '../features/members/providers/client_record_disposal_providers.dart';
import '../features/members/providers/client_record_hold_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The live disposal, on the selected business's client (main.dart).
final Override clientRecordDisposalFromApp = clientRecordDisposalRepositoryProvider.overrideWith(
  (ref) => SupabaseClientRecordDisposal(ref.watch(selectedWorkspaceClientProvider)),
);

/// The live holds, on the same client.
final Override clientRecordHoldsFromApp = clientRecordHoldsRepositoryProvider.overrideWith(
  (ref) => SupabaseClientRecordHolds(ref.watch(selectedWorkspaceClientProvider)),
);
