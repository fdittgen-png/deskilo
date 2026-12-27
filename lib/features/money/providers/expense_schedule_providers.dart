// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/navigation/event_sources.dart';
import '../../../core/trace/traced.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/recurring_cost_matching.dart';
import '../domain/expense_schedule.dart';
import '../domain/purchase.dart' show purchaseManagePermission;
import '../presentation/purchase_source_opener.dart';
import 'money_providers.dart';
import 'premises_lease_providers.dart';
import 'purchase_providers.dart';
import 'supplier_providers.dart';

part 'expense_schedule_providers.g.dart';

/// #767 — my recurring expense schedules (or the workspace's, for the
/// finance/expense permissions — RLS decides what comes back).
@riverpod
Future<List<ExpenseSchedule>> expenseSchedules(Ref ref, String workspaceId) =>
    ref.watch(expenseRepositoryProvider).fetchExpenseSchedules(workspaceId);

/// The suppliers a new schedule may name: the workspace's ACTIVE ones while
/// the suppliers are switched on, none otherwise.
@riverpod
Future<List<Supplier>> scheduleSuppliers(Ref ref, String workspaceId) async {
  final on = ref
      .watch(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.supplyExpenses);
  if (!on) return const [];
  final all = await ref.watch(suppliersProvider(workspaceId).future);
  return [for (final s in all) if (s.isActive) s];
}

/// The member's materialised occurrences — the awaiting and rejected
/// ones are what the Payments face presents for confirmation.
@riverpod
Future<List<ExpenseOccurrence>> expenseOccurrences(
  Ref ref,
  String workspaceId,
) =>
    ref.watch(expenseRepositoryProvider).fetchExpenseOccurrences(workspaceId);

/// #767 — the client-side clock for scheduled expenses: the first member
/// who opens Finances in a session materialises what is due (the
/// morning cron is the other clock). Idempotent — the sweep only fills
/// gaps up to today.
@Riverpod(keepAlive: true)
Future<int> expenseScheduleSweep(Ref ref, String workspaceId) async {
  final features = ref.read(enabledFeaturesSyncProvider);
  if (!features.contains(WorkspaceFeature.scheduledExpenses)) return 0;
  return traced(
    'money',
    'sweep expense schedules',
    () => ref.read(expenseRepositoryProvider).sweepExpenseSchedules(workspaceId),
    source: expenseScheduleSweepProvider.name,
  );
}

/// #2573 — an expense request opens the purchase document it was filed as,
/// while purchases are on. Put in the scope's overrides by the composition
/// root (main and the demonstration).
final eventSourceOpenersFromMoney = eventSourceOpenersProvider.overrideWith(
  (ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.purchases)
      ? {'expense': PurchaseSourceOpener(ref.watch(purchaseRepositoryProvider))}
      : const <String, EventSourceOpener>{},
);

/// Whether the person may end a contract the business pays: managePurchases held, whatever is switched on, so that
/// what runs can always be ended. The server decides again.
final mayEndBusinessContractsProvider = Provider<bool>(
  (ref) => ref.watch(myPermissionsProvider).any((p) => p.wireName == purchaseManagePermission),
);

/// Finds the contracts of a supplier that still run.
final runningCostsProvider = Provider<RunningCosts>((ref) => RunningCosts(ref.watch(expenseRepositoryProvider)));

/// Finds the period of a running contract a bill is for, and matches the bill to it.
final recurringCostMatchingProvider = Provider<RecurringCostMatching>(
  (ref) => RecurringCostMatching(
    ref.watch(purchaseRepositoryProvider),
    ref.watch(leaseCommitmentRepositoryProvider),
  ),
);

/// Whether the pages of the suppliers are open in the business.
final suppliersOpenProvider = Provider<bool>((ref) => suppliersOpenWith(ref.watch(enabledFeaturesSyncProvider)));

/// #5207 -- whether the person may capture supplier bills: purchases on and
/// managePurchases held. The server decides again.
final mayCapturePurchasesProvider = Provider<bool>(
  (ref) =>
      ref
          .watch(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.purchases) &&
      ref
          .watch(myPermissionsProvider)
          .any((p) => p.wireName == purchaseManagePermission),
);
