// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the passes bought online and their withdrawal notices are read and settled. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart';
import '../data/supabase_withdrawals.dart';
import '../domain/withdrawal_notices.dart';
import 'money_workspace_seam.dart' show selectedWorkspaceClientProvider;

export '../domain/withdrawal_notices.dart';

/// The port of one business, or (null) the person's own across the businesses they bought from.
final withdrawalPortProvider = Provider.family<WithdrawalPort, String?>(
  (ref, workspace) => SupabaseWithdrawals(
    workspace == null ? ref.watch(personalClientProvider) : ref.watch(selectedWorkspaceClientProvider),
  ),
);

/// The passes the signed-in person bought online in one business, or (null) in all of them.
final boughtPassesProvider = FutureProvider.autoDispose.family<List<BoughtPass>, String?>(
  (ref, workspace) => ref.watch(withdrawalPortProvider(workspace)).passes(workspace),
  name: 'boughtPassesProvider',
);

/// The notices a business received, the open ones first.
final withdrawalNoticesProvider = FutureProvider.autoDispose.family<List<WithdrawalNotice>, String>(
  (ref, workspace) => ref.watch(withdrawalPortProvider(workspace)).notices(workspace),
  name: 'withdrawalNoticesProvider',
);
