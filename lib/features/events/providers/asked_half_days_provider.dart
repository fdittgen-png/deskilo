// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/workspace_providers.dart';
import 'event_providers.dart';

export 'event_providers.dart' show eventRepositoryProvider, eventsProvider;

/// A month ('YYYY-MM') of a business.
typedef BusinessMonth = ({String workspaceId, String period});

/// The half days, all requests together, that the person looking asked for in a month and that still wait for a
/// decision, however long ago they were asked for.
final askedHalfDaysProvider = FutureProvider.autoDispose
    .family<int, BusinessMonth>((ref, month) async {
      final repository = ref.watch(eventRepositoryProvider);
      final me = await ref.watch(myMemberProvider.future);
      if (me == null) return 0; // who is no member asked for nothing
      return repository.fetchWaitingHalfDays(
        month.workspaceId,
        memberId: me.id,
        period: month.period,
      );
    });
