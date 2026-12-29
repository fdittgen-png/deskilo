// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which businesses ended a membership of the signed-in person after a move. It stands here because the pages of several features tell
// the person, and with it the server of a move, which the pages of the move read as well.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../data/supabase_business_move_repository.dart';
import '../domain/business_move.dart';
import 'operation_context_providers.dart';

/// The move on the server the selected business is on.
final businessMoveRepositoryProvider = Provider<BusinessMoveRepository>(
  (ref) => SupabaseBusinessMoveRepository(ref.watch(selectedWorkspaceClientProvider)),
);

/// The businesses that ended a membership of the signed-in person after a move. Nothing when this server cannot say it: the notice is
/// no reason to hold up a page.
final endedAccessProvider = FutureProvider.autoDispose<List<String>>(
  (ref) async {
    try {
      return await ref.watch(businessMoveRepositoryProvider).endedAccess();
    } on Object catch (error, st) {
      TraceLogger.instance.log(TraceLevel.info, 'instance', 'ended memberships not read', error: error, stackTrace: st);
      return const [];
    }
  },
  retry: (_, _) => null,
  name: 'endedAccessProvider',
);
