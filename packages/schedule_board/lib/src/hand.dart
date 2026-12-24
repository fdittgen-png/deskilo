// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';
import 'package:schedule_board_core/schedule_board_core.dart';

import 'surface.dart';

/// Which part of an item is held.
enum ItemPart { whole, start, end }

/// The one way from a pointer or a key to the [EditSession]: it takes an item (or free time), carries it over the surface
/// and lets go. Views differ in their surface only.
final class BoardHand<T> {
  BoardHand({required this.session, required this.math, required this.surface});

  final EditSession<T> session;
  PlacementMath math;
  BoardSurface surface;
  ({BoardItem<T>? item, Placement from, Spot spot, ItemPart part})? _held;

  bool get isHolding => session.inHand != null;

  /// Takes [item] by [part] at [point]; without an item, begins to draw a new one. False when nothing can be taken there.
  bool take(Offset point, {BoardItem<T>? item, ItemPart part = ItemPart.whole}) {
    final spot = surface.spotAt(point);
    if (spot == null) return false;
    final from = item?.placement ?? math.drawn(spot, spot);
    if (!session.begin(from, item: item)) return false;
    _held = (item: item, from: from, spot: spot, part: part);
    return true;
  }

  void carry(Offset point) {
    final held = _held, over = surface.spotAt(point);
    if (held == null || over == null) return;
    final item = held.item;
    session.propose(switch (held.part) {
      _ when item == null => math.drawn(held.spot, over),
      ItemPart.start => math.resized(held.from, held.spot, over, start: true),
      ItemPart.end => math.resized(held.from, held.spot, over),
      ItemPart.whole => math.moved(
        held.from,
        held.spot,
        over,
        keepResource: !item.can(ItemAct.reassign),
        keepTime: !item.can(ItemAct.move),
      ),
    });
  }

  Future<void> letGo() {
    _held = null;
    return session.commit();
  }

  void putBack() {
    _held = null;
    session.cancel();
  }

  /// A new item of the usual length at [spot], where the person tapped.
  Future<void> placeAt(Spot spot) async {
    if (session.begin(math.placed(spot))) await session.commit();
  }

  /// Moves [item] by [steps] at once, as a screen reader's action does.
  Future<void> step(BoardItem<T> item, int steps, {bool endOnly = false}) async {
    if (!session.begin(item.placement, item: item)) return;
    final placement = item.placement;
    session.propose(
      placement.allDay
          ? math.nudged(placement, days: steps, endOnly: endOnly)
          : math.nudged(placement, steps: steps, endOnly: endOnly),
    );
    await session.commit();
  }

  /// Carries what is held one step in [direction]; only its end when [endOnly].
  void nudge(TraversalDirection direction, {bool endOnly = false}) {
    final held = session.inHand;
    if (held?.after == null) return;
    final next = surface.nudged(held!.after!, direction, math, endOnly: endOnly);
    final item = held.item;
    if (next == null || item != null && !_allows(item, held.after!, next, endOnly)) return;
    session.propose(next);
  }

  static bool _allows<T>(BoardItem<T> item, Placement from, Placement to, bool endOnly) => endOnly
      ? item.can(ItemAct.resize)
      : (from.startsWith(to) || item.can(ItemAct.move)) &&
            (from.resourceId == to.resourceId || item.can(ItemAct.reassign));
}
