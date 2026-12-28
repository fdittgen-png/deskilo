// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the line of the basket the till's tools work on: the one the cashier touched last, else the last one rung up. A touch is
// remembered with what the basket held then (its size and the item of that line), so a basket that changed (a line taken out, the next
// customer) never leaves a tool acting on another line than the one that was meant: the selection simply lapses.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/counter_till.dart';
import '../domain/till_layout.dart' show TillFunction, TillWidgetKind;

class TillSelection extends ChangeNotifier {
  int? _index;
  int _count = 0;
  String? _itemId;

  /// Remembers [index] of [lines] as the line the tools work on.
  void select(int index, List<TillLine> lines) {
    if (index < 0 || index >= lines.length) return;
    _index = index;
    _count = lines.length;
    _itemId = lines[index].itemId;
    notifyListeners();
  }

  /// The selected line of [lines], or null when none was touched or the basket is no longer what it was.
  int? selectedIn(List<TillLine> lines) {
    final i = _index;
    return i != null && i < lines.length && lines.length == _count && lines[i].itemId == _itemId ? i : null;
  }

  /// The line the tools work on: the selected one, else the last line rung up -- never a deposit that came with an item
  /// (#4448: a syrup's bottle deposit is the basket's last line; the calculator then set the deposit's quantity, not the
  /// syrup's). Changing the item carries its deposit along. -1 for an empty basket.
  int targetIn(List<TillLine> lines) => selectedIn(lines) ?? lines.lastIndexWhere((l) => l.depositFor == null);
}

/// The selection of the till on screen.
final tillSelectionProvider = Provider<TillSelection>((ref) {
  final selection = TillSelection();
  ref.onDispose(selection.dispose);
  return selection;
});

/// Where the cashier is on a till's layout: a page of it (from 0), or all the items the business sells.
typedef TillPlace = ({int page, bool all});

/// The place on the layout, kept while the till is open: a window that is resized moves the basket beside or under the keys,
/// and the cashier stays on the page chosen.
class _TillPlaceNotifier extends Notifier<TillPlace> {
  @override
  TillPlace build() => (page: 0, all: false);

  /// Goes to page [page], or with [all] to every item.
  void go(int page, {bool all = false}) => state = (page: page, all: all);
}

/// The place on the till's layout ([_TillPlaceNotifier]).
final tillPlaceProvider = NotifierProvider.autoDispose<_TillPlaceNotifier, TillPlace>(_TillPlaceNotifier.new, name: 'tillPlaceProvider');

/// What the till's shown layout holds on every page at this window's size: its function keys ([TillFunction]) and its
/// tools ([TillWidgetKind]). The basket beside it leaves out what the layout already shows: its Take cash or Take card
/// where the layout has that key (#4692), its total where the layout has a total cell (#4693). Empty for the generated keys.
final tillLaidOutProvider = Provider<ValueNotifier<Set<Enum>>>((ref) {
  final laid = ValueNotifier<Set<Enum>>(const {});
  ref.onDispose(laid.dispose);
  return laid;
});
