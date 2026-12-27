// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The storage places that stand at a place or in it, and the form of a new one that stands there.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/place_seams.dart';
import '../../core/navigation/routes.dart';
import '../../core/places/plan_places.dart';
import '../../features/stock/domain/stock_config.dart';
import '../../features/stock/presentation/stock_place_editor.dart';
import '../../features/stock/providers/stock_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'place_form.dart';
import 'place_reach.dart';

/// The storage places in use that say themselves that they stand here. What stands at a whole site is not said of a room in
/// it: nobody knows where in the site it is. A place whose link is not open to this person is not counted.
final _goodsSaid = FutureProvider.autoDispose.family<PlaceUseSaid?, PlaceRef>((ref, place) async {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspaceId == null) return null;
  final read = ref.watch(stockPlaceConfigsProvider(workspaceId).future);
  final reachRead = placeReachOf(ref, place);
  await Future.wait<Object?>([read, reachRead]);
  final reach = await reachRead;
  final here = [
    for (final store in await read)
      if (store.active && reach != null && reach.holds(store.ownStanding?.place?.id)) store,
  ];
  if (here.isEmpty) return null;
  return PlaceUseSaid(
    text: (context) => here.length == 1 ? _nameOf(here.single) : context.l10n.placeStores(here.length),
    open: (context, _) => unawaited(context.push(Routes.stockPlaces)),
  );
}, retry: (_, _) => null, name: '_goodsSaid');

/// What [store] is called: its name, or its code where it has none.
String _nameOf(StockPlaceConfig store) => store.name.isEmpty ? store.code : store.name;

/// The goods kept at a place.
final PlaceUse goodsHere = PlaceUse(said: _goodsSaid.call, again: (ref) => ref.invalidate(stockPlaceConfigsProvider));

/// Keeps goods at a place: a new storage place that stands there.
final PlaceUseAdd addGoodsHere = PlaceUseAdd(
  name: 'goods',
  icon: Icons.inventory_2_outlined,
  label: (l10n) => l10n.placeAddGoods,
  offers: (place) => place.kind != PlaceKind.unknown,
  open: (context, ref, place) => withRead(context, ref, stockPlaceConfigsProvider.call, (workspace, all) async {
    final saved = await showStockPlaceEditor(
      context,
      ref.read(stockConfigCommandsProvider),
      workspaceId: workspace.id,
      place: null,
      all: all,
      stands: place.ref,
    );
    if (saved && context.mounted) ref.invalidate(stockPlaceConfigsProvider);
  }),
);
