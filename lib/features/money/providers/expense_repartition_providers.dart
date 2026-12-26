// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/trace/traced.dart';
import '../../workspace/providers/workspace_providers.dart';
import 'money_providers.dart';

part 'expense_repartition_providers.g.dart';

/// #828 — the workspace's distributions, newest first.
@riverpod
Future<List<ExpenseRepartition>> expenseRepartitions(Ref ref) async {
  final repository = ref.watch(expenseRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return traced(
    'money',
    'expense repartitions',
    () => repository.fetchExpenseRepartitions(workspaceId),
    source: expenseRepartitionsProvider.name,
  );
}
