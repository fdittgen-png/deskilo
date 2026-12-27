// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/trace/traced.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/usage_record.dart';
import 'money_providers.dart';

part 'usage_providers.g.dart';

/// #2590 — one month of usage as a PURE read, with how complete it is: it
/// records nothing, and a month nobody has recorded reads as incomplete.
/// #5161 — it names no member: the server answers what the reader may see,
/// and narrowing to one person (#833) is not offered.
@riverpod
Future<UsageRead> usageRead(Ref ref, String period) async {
  final queries = ref.watch(memberAccountQueriesProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null || period.isEmpty) return const UsageRead(records: []);
  return traced(
    'money',
    'usage read',
    () => queries.readUsageRecords(
          workspaceId: workspaceId,
          period: period,
        ),
    source: usageReadProvider.name,
  );
}
