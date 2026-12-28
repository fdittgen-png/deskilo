// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Taking goods of a delivery back, which the stock does: money never imports it.
abstract interface class GoodsBackSeam {
  /// Whether this person may take goods back here: the function for returns is on, and they work with the stock.
  bool offered(WidgetRef ref);

  /// Opens the form for the goods that left with [movementIds], after a choice when there are several; true when some
  /// came back.
  Future<bool> takeBack(BuildContext context, WidgetRef ref, {required String workspaceId, required List<String> movementIds});
}

/// The stock's side of it; null in an app that has no stock.
final goodsBackSeamProvider = Provider<GoodsBackSeam?>((ref) => null, name: 'goodsBackSeamProvider');
