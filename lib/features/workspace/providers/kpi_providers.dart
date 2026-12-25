// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1918 — the KPI repository, overridable in tests.
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/settings/active_settings.dart';
import '../../../core/settings/setting_defaults.g.dart';

import '../../../core/time/workspace_calendar.dart';
import '../data/bi_query_coordinator.dart';
import '../data/fan_out_batch_reader.dart';
import '../data/supabase_kpi_repository.dart';
import '../domain/bi_batch.dart';
import '../domain/kpi_bank.dart';
import '../domain/kpi_purchases.dart';
import 'bi_windowed_reader.dart';
import 'workspace_providers.dart';

part 'kpi_providers.g.dart';

/// Makes [ref] depend on the reader's current features and rights: a right
/// revoked or a feature switched off asks the figure again, and the
/// server's answer under the new rights replaces the one read before — a
/// figure is never kept past the right that let it be read.
void watchReaderRights(Ref ref) => ref
  ..watch(enabledFeaturesSyncProvider)
  ..watch(myPermissionsProvider);

@Riverpod(keepAlive: true)
KpiRepository kpiRepository(Ref ref) =>
    SupabaseKpiRepository(ref.watch(selectedWorkspaceClientProvider));

/// Reads the classes held where no server batch does: the Demo's reader; null everywhere else.
@Riverpod(keepAlive: true)
SessionFiguresReader? sessionFiguresReader(Ref ref) => null;

/// Reads the three amounts of the classes where no server batch does: the Demo's reader; null everywhere else.
@Riverpod(keepAlive: true)
SessionSalesReader? sessionSalesReader(Ref ref) => null;

/// #2578 — many figures in one read. The server's batch when the KPI
/// repository is the server's; otherwise (tests, the demonstration) each
/// figure is asked of the repository on its own.
@Riverpod(keepAlive: true)
KpiBatchReader biBatchReader(Ref ref) {
  final kpis = ref.watch(kpiRepositoryProvider);
  final coordinator = BiQueryCoordinator(
    kpis is SupabaseKpiRepository
        ? SupabaseBiBatchReader(kpis.client)
        : FanOutBatchReader(
            kpis,
            ref.watch(financeKpiRepositoryProvider),
            windowedFigureReader(ref),
            ref.watch(sessionFiguresReaderProvider),
            ref.watch(sessionSalesReaderProvider),
          ),
    // #2578 — the workspace's bound, read per batch (never watched: a
    // settings change must not drop the batches in flight).
    batchMax: () {
      final settings = ref.read(activeSettingsProvider);
      const key = 'bi.batch_max_requests';
      return settings != null && settings.definitions.containsKey(key)
          ? settings.read<int>(key)
          : SettingDefaults.biBatchMaxRequests;
    },
  );
  ref.onDispose(coordinator.dispose);
  return coordinator;
}

/// #1924 — the finance KPIs.
@Riverpod(keepAlive: true)
FinanceKpiRepository financeKpiRepository(Ref ref) =>
    SupabaseFinanceKpiRepository(ref.watch(selectedWorkspaceClientProvider));

/// One read per workspace and months, shared by every finance card.
@Riverpod(retry: kpiRetry)
Future<FinanceSummaryKpi> financeSummary(
  Ref ref,
  String workspaceId,
  String fromMonth,
  String toMonth,
) {
  watchReaderRights(ref);
  return ref
      .watch(financeKpiRepositoryProvider)
      .summary(workspaceId, fromMonth: fromMonth, toMonth: toMonth);
}

/// #2582 — the purchase figures.
@Riverpod(keepAlive: true)
PurchaseKpiRepository purchaseKpiRepository(Ref ref) =>
    SupabasePurchaseKpiRepository(ref.watch(selectedWorkspaceClientProvider));

/// One read per workspace and months, shared by every purchase card.
@Riverpod(retry: kpiRetry)
Future<PurchaseSummaryKpi> purchaseSummary(
  Ref ref,
  String workspaceId,
  String fromMonth,
  String toMonth,
) {
  watchReaderRights(ref);
  return ref
      .watch(purchaseKpiRepositoryProvider)
      .summary(workspaceId, fromMonth: fromMonth, toMonth: toMonth);
}

/// #5206 — the bank figures.
@Riverpod(keepAlive: true)
BankKpiRepository bankKpiRepository(Ref ref) =>
    SupabaseBankKpiRepository(ref.watch(selectedWorkspaceClientProvider));

/// One read per workspace and months, shared by every bank card.
@Riverpod(retry: kpiRetry)
Future<BankMovementsKpi> bankMovements(
  Ref ref,
  String workspaceId,
  String fromMonth,
  String toMonth,
) {
  watchReaderRights(ref);
  return ref
      .watch(bankKpiRepositoryProvider)
      .movements(workspaceId, fromMonth: fromMonth, toMonth: toMonth);
}

/// #2582 C2 — the cost figures.
@Riverpod(keepAlive: true)
CostKpiRepository costKpiRepository(Ref ref) =>
    SupabaseCostKpiRepository(ref.watch(selectedWorkspaceClientProvider));

/// One read per workspace and months, shared by every cost card.
@Riverpod(retry: kpiRetry)
Future<CostSummaryKpi> costSummary(
  Ref ref,
  String workspaceId,
  String fromMonth,
  String toMonth,
) {
  watchReaderRights(ref);
  return ref
      .watch(costKpiRepositoryProvider)
      .summary(workspaceId, fromMonth: fromMonth, toMonth: toMonth);
}

/// Seat utilisation of one calendar month, on the workspace clock: the
/// month starts at local midnight of its first day, whatever DST does.
///
/// #2561 L4 -- the clock is the calendar of the workspace's captured
/// context; a month of a workspace that is not the captured one is refused,
/// never measured on another workspace's (or the device's) midnights.
@Riverpod(retry: kpiRetry)
Future<SeatCapacityKpi> seatCapacityMonth(
  Ref ref,
  String workspaceId,
  int year,
  int month,
) async {
  watchReaderRights(ref);
  final repository = ref.watch(kpiRepositoryProvider);
  final context = await ref.watch(workspaceContextProvider.future);
  if (context == null || context.target.workspaceId != workspaceId) {
    throw WorkspaceCalendarUnavailable(
      'no captured calendar for workspace $workspaceId',
    );
  }
  final calendar = context.calendar;
  return repository.seatCapacity(
    workspaceId,
    from: calendar.at(year, month, 1),
    to: calendar.at(year, month + 1, 1),
  );
}
