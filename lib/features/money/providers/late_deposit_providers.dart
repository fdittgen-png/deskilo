// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- where the late deposits are read and settled. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_late_deposits.dart';
import '../domain/late_deposits.dart';
import 'money_workspace_seam.dart' show selectedWorkspaceClientProvider;

export '../domain/late_deposits.dart';

final lateDepositPortProvider = Provider<LateDepositPort>(
  (ref) => SupabaseLateDeposits(ref.watch(selectedWorkspaceClientProvider)),
);

/// The lapsed deposits of [workspaceId] that money arrived for, the open ones first.
final lateDepositsProvider = FutureProvider.autoDispose.family<List<LateDeposit>, String>(
  (ref, workspaceId) => ref.watch(lateDepositPortProvider).list(workspaceId),
  name: 'lateDepositsProvider',
);
