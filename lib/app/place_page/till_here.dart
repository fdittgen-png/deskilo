// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tills that sell at a place: those of a site, and those whose selling place stands at the place or in it.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/place_seams.dart';
import '../../core/navigation/routes.dart';
import '../../core/places/plan_places.dart';
import '../../features/money/providers/till_drawer_providers.dart';
import '../../features/stock/domain/stock_config.dart';
import '../../features/stock/providers/stock_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'place_reach.dart';

/// Whether this person may read the storage places at all.
bool _readsStores(Ref ref) {
  final held = ref.watch(myPermissionsProvider);
  return ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.stockManagement) &&
      (held.contains(WorkspacePermission.viewStock) || held.contains(WorkspacePermission.manageStock));
}

/// The tills in use here. Where a selling place stands is said to those who read the storage places; anybody else sees the
/// tills of a site alone.
final _tillSaid = FutureProvider.autoDispose.family<PlaceUseSaid?, PlaceRef>((ref, place) async {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspaceId == null) return null;
  final read = ref.watch(tillDrawerProvider(workspaceId).future);
  final storesRead = _readsStores(ref)
      ? ref.watch(stockPlaceConfigsProvider(workspaceId).future)
      : Future.value(const <StockPlaceConfig>[]);
  final reachRead = placeReachOf(ref, place);
  await Future.wait<Object?>([read, storesRead, reachRead]);
  final reach = await reachRead;
  if (reach == null) return null;
  final standing = {for (final store in await storesRead) store.id: store.standing?.place?.id};
  final here = [
    for (final till in await read)
      if (till.active && (reach.holds(till.siteId) || reach.holds(standing[till.sellingPlaceId]))) till,
  ];
  if (here.isEmpty) return null;
  return PlaceUseSaid(
    text: (context) => here.length == 1 ? here.single.name : context.l10n.placeTills(here.length),
    open: (context, _) => unawaited(context.push(Routes.tillDrawer)),
  );
}, retry: (_, _) => null, name: '_tillSaid');

/// The tills of a place.
final PlaceUse tillHere = PlaceUse(
  said: _tillSaid.call,
  again: (ref) => ref
    ..invalidate(tillDrawerProvider)
    ..invalidate(stockPlaceConfigsProvider),
);
