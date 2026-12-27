// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the sites side by side, asked again when the business, the rights or the functions change.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/settled_value.dart';
import '../data/supabase_kpi_repository.dart';
import '../data/supabase_site_figures.dart';
import '../domain/bi_query.dart' show BiPeriod;
import '../domain/kpi_contract.dart' show KpiForbidden;
import '../domain/kpi_not_here.dart';
import '../domain/site_figures.dart';
import 'kpi_providers.dart';
import 'workspace_providers.dart';

export '../domain/bi_query.dart' show BiPeriod;
export '../domain/site_figures.dart';

/// Where the figures come from: the server that answers the other figures. The Demo puts its own here.
final siteFiguresRepositoryProvider = Provider<SiteFiguresRepository>(
  (ref) => switch (ref.watch(kpiRepositoryProvider)) {
    final SupabaseKpiRepository server => SupabaseSiteFigures(server.client),
    _ => const _NoSiteFigures(),
  },
  name: 'siteFiguresRepositoryProvider',
);

/// Answers with "not here yet" where nothing knows the figures.
class _NoSiteFigures implements SiteFiguresRepository {
  const _NoSiteFigures();

  @override
  Future<SiteFigures> read(String workspaceId, BiPeriod period) async => throw const KpiNotHere();
}

/// The figures of the sites open to this person now.
final siteFiguresOpenProvider = Provider<Set<SiteFigure>>(
  (ref) => openSiteFigures(ref.watch(enabledFeaturesSyncProvider), ref.watch(myPermissionsProvider)),
  name: 'siteFiguresOpenProvider',
);

/// Whether the page of the figures has something to say: a figure is open and the business has more than one site.
final siteFiguresShownProvider = Provider<bool>(
  (ref) => ref.watch(siteFiguresOpenProvider).isNotEmpty && (ref.watch(sitesProvider).settled?.length ?? 0) > 1,
  name: 'siteFiguresShownProvider',
);

/// Whose figures are asked for, and of which months. The business is part of the question, so that the figures of one are never
/// shown under the name of another while the new ones are read.
typedef SiteFiguresQuestion = ({String workspaceId, BiPeriod period});

/// The figures of the sites of a business in the months of a period, read again when the open figures change.
final siteFiguresProvider = FutureProvider.autoDispose.family<SiteFigures, SiteFiguresQuestion>((ref, asked) {
  // by name, because a set is never equal to another
  final open = ref.watch(siteFiguresOpenProvider.select((figures) => figures.map((f) => f.wire).join(' ')));
  if (open.isEmpty) throw const KpiForbidden();
  return ref.watch(siteFiguresRepositoryProvider).read(asked.workspaceId, asked.period);
}, retry: (_, _) => null, name: 'siteFiguresProvider');
