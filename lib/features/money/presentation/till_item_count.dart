// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How many items the till can sell as it stands: the same count that decides whether its layout stands.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/counter_till.dart';
import '../domain/till_layout_hold.dart';
import '../domain/till_reach.dart';
import '../providers/till_layout_providers.dart';
import '../providers/till_providers.dart';

/// The items of [keys] that can be rung up at the till of [workspaceId] on a window of [window]: those its published layout
/// reaches, else those with a key made from the items. A read that failed or still runs is told as such, never as none.
AsyncValue<int> tillItemsToSell(WidgetRef ref, {required String workspaceId, required AsyncValue<List<TillKey>> keys, required Size window}) {
  final items = keys.value;
  if (items == null) return keys.whenData((k) => k.length);
  final session = ref.watch(tillSessionProvider(workspaceId));
  final till = session.tillId;
  if (till != null && ref.watch(tillLayoutsOnProvider)) {
    final read = ref.watch(tillPublishedLayoutProvider((workspaceId: workspaceId, tillId: till))).value;
    final hold = ref.watch(tillLayoutHoldsProvider)[till] ?? const TillLayoutHold();
    final layout = tillLayoutShown(hold, read, saleOpen: !session.state.value.empty).layout;
    final reached = layout == null ? const <String>{} : tillReachableItems(layout, items, width: window.width, height: window.height);
    if (reached.isNotEmpty) return AsyncValue.data(reached.length);
  }
  return AsyncValue.data(items.where((k) => k.canBeSold).length);
}
