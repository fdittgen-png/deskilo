// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures the Overview puts first, chosen from the kind of the business and from what each read answered.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/bi_modules.dart';
import '../domain/bi_query.dart';
import '../domain/bi_result.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_overview.dart';
import '../domain/overview_kind_figures.dart';
import '../domain/workspace_feature.dart';
import 'bi_providers.dart';
import 'my_business_kind_providers.dart';
import 'workspace_providers.dart';

/// Whether [error] is the answer of a server from before [module] could be read this way: it does not know the figure,
/// or it still refuses the month's invoices while the status page is off.
bool _fromOlderServer(Object? error, BiModule module, Set<WorkspaceFeature> features) => switch (error) {
  KpiUnavailable(reason: 'older_server') => true,
  KpiForbidden() => module.id == 'finance.invoiced' && !features.contains(WorkspaceFeature.workspaceStatus),
  _ => false,
};

/// Where [module] stands after its read of this month in [workspaceId].
FigureStand watchFigureStand(WidgetRef ref, String workspaceId, BiModule module) {
  final features = ref.watch(enabledFeaturesSyncProvider);
  final AsyncValue<BiResult> read = ref.watch(biModuleResultProvider(workspaceId, module.id, const BiQueryContext()));
  if (read.hasError) {
    if (_fromOlderServer(read.error, module, features)) return FigureStand.notThere;
    // what the server refuses stays refused however often it is asked; anything else may be tried again in its place
    return read.error is KpiUnavailable || read.error is KpiForbidden ? FigureStand.noAnswer : FigureStand.stands;
  }
  final current = read.value?.total.current;
  if (current == null) return FigureStand.reading;
  return switch (current.detail) {
    OverviewFigure(severalCurrencies: true) => FigureStand.stands,
    _ => current.unknown ? FigureStand.noAnswer : FigureStand.stands,
  };
}

/// The first figures of [workspaceId] among [modules], and whether they are still being read. Nothing is chosen before
/// the kind of the business is known, or known to be unreadable: the page then takes the row of no kind.
({List<BiModule> first, bool reading}) watchFirstFigures(WidgetRef ref, String workspaceId, List<BiModule> modules) {
  final kinds = ref.watch(myBusinessKindsProvider);
  if (!kinds.hasValue && !kinds.hasError) return (first: const [], reading: true);
  final kind = kinds.hasError ? null : kinds.value?[workspaceId];
  return chooseFirstFigures(overviewCandidates(kind, modules), (m) => watchFigureStand(ref, workspaceId, m));
}
