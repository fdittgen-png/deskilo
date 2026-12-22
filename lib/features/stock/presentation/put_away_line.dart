// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of one line of a put-away, as the form holds them.
import 'package:flutter/widgets.dart';

import '../../../core/ui/form_kit.dart';
import '../domain/put_away_progress.dart';
import '../domain/stock_receiving.dart';
import 'put_away_tags.dart';

/// One delivered line being put away: how much, where, as which variant and lot, and at which cost.
class PutAwayLine {
  PutAwayLine(this.line, String quantity, {required this.cost})
    : qty = TextEditingController(text: quantity),
      lot = TextEditingController(),
      total = TextEditingController(),
      rate = TextEditingController(),
      focus = FocusNode();

  final DeliveredLineProgress line;
  final TextEditingController qty;
  final TextEditingController lot;

  /// The tags read, for an item tagged piece by piece.
  final PieceTags tags = PieceTags();
  final TextEditingController total;
  final TextEditingController rate;

  /// The quantity field's focus: a repeated scan that asks for the quantity puts the person there.
  final FocusNode focus;

  /// A scan counted this line (the first scan replaces the quantity the form started with).
  bool scanned = false;

  /// The unit the quantity is counted in when it is not the line's; null: the line's.
  String? unit;

  /// The place chosen for this line alone; null: it follows the delivery.
  String? place;
  String? variant;
  DateRead expiry = (date: null, problem: null);

  /// What the goods cost: the order's price, a total entered, or not known.
  PutAwayCostChoice cost;

  /// Lets go of the fields.
  void dispose() {
    qty.dispose();
    lot.dispose();
    tags.dispose();
    total.dispose();
    rate.dispose();
    focus.dispose();
  }
}
