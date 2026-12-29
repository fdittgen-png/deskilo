// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the form for goods opens: "Change" on an item's page names a place, and the form shows it with the focus on it.
import 'package:flutter/material.dart';

/// The places of the form an item's page leads to: one for each use, and the group. [startKeeping] is the place of [keep] for
/// a service that becomes an item of the stock: that use is switched on as the form opens.
enum StockItemFormPlace { sell, buy, group, keep, startKeeping, lots, packs, variants, components }

/// The place one form opens at. It is gone to once: a use switched off and on later does not take the focus again.
class StockItemOpening {
  StockItemOpening(StockItemFormPlace? place) : _place = place == StockItemFormPlace.startKeeping ? StockItemFormPlace.keep : place;

  StockItemFormPlace? _place;

  /// Whether the form opens at [place]; true once.
  bool take(StockItemFormPlace place) {
    if (_place != place) return false;
    _place = null;
    return true;
  }
}

/// The fields of [place]. Where the form opens there, they are brought into view and the first of them has the focus.
class StockItemFormAt extends StatefulWidget {
  StockItemFormAt({required this.place, required this.opening, required this.child}) : super(key: ValueKey('stock-item-form-at-${place.name}'));

  final StockItemFormPlace place;

  /// Null where the form opens at its start.
  final StockItemOpening? opening;
  final Widget child;

  @override
  State<StockItemFormAt> createState() => _StockItemFormAtState();
}

/// Goes to the place after the first frame, when its fields stand.
class _StockItemFormAtState extends State<StockItemFormAt> {
  /// Holds the fields. It takes the focus itself only where none of them can, as for a price another person changes.
  final _node = FocusNode(skipTraversal: true, debugLabel: 'stock item form place');

  @override
  void initState() {
    super.initState();
    if (widget.opening?.take(widget.place) ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _go());
    }
  }

  void _go() {
    if (!mounted) return;
    Scrollable.ensureVisible(context);
    (_node.traversalDescendants.firstOrNull ?? _node).requestFocus();
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(focusNode: _node, child: widget.child);
}
