// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The joinings of a business as the pages read them.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/parties/record_joining.dart';
import '../../features/money/data/supabase_record_joinings.dart';
import '../../features/money/providers/credit_providers.dart' show moneyClientProvider;

/// Where records are joined and separated.
final recordJoiningsProvider = Provider<RecordJoinings>(
  (ref) => SupabaseRecordJoinings(ref.watch(moneyClientProvider)),
  name: 'recordJoiningsProvider',
);

/// Both records of a joining somebody prepares. No silent retry: a refusal is shown at once.
final recordJoinPreviewProvider = FutureProvider.autoDispose
    .family<RecordJoinPreview, ({String workspaceId, String one, String other})>(
      (ref, pair) => ref.watch(recordJoiningsProvider).preview(pair.workspaceId, one: pair.one, other: pair.other),
      retry: (_, _) => null,
      name: 'recordJoinPreviewProvider',
    );

/// The joinings of a business that hold.
final openRecordJoiningsProvider = FutureProvider.autoDispose.family<List<RecordJoining>, String>(
  (ref, workspaceId) => ref.watch(recordJoiningsProvider).open(workspaceId),
  retry: (_, _) => null,
  name: 'openRecordJoiningsProvider',
);
