// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Refused goods of a purchase order that are sent again: who says it, and why the server did not take what a buyer said.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/counterpart.dart';

/// Whether the linked supplier says itself which refused goods of the order [orderId] it sends again: it shares the order.
bool supplierSaysGoodsAgain(List<Counterpart>? rows, String orderId) =>
    counterpartOf(rows, CounterpartKind.purchaseOrder, orderId)?.state == CounterpartState.linked;

/// Why the server did not take what the buyer said of refused goods, where the closing of a rest has no words for it.
enum PurchaseGoodsAgainRefusal {
  /// The order is shared: the supplier says it.
  linked('linked'),

  /// Others already arrived in their place.
  cameAgain('came_again');

  const PurchaseGoodsAgainRefusal(this.wire);

  /// The server's word.
  final String wire;

  /// The refusal in [error]; null for any other error.
  static PurchaseGoodsAgainRefusal? of(Object error) {
    final code = serverErrorCode(error);
    final details = serverErrorDetails(error);
    if (details == null || code != DkCode.dkg32 && code != DkCode.dkx12) return null;
    try {
      final r = JsonReader.of(jsonDecode(details), context: 'refused goods sent again');
      final word = r.stringOrNull('reason') ?? r.stringOrNull('problem');
      return values.where((v) => v.wire == word).firstOrNull;
    } on Object catch (e, st) {
      // a detail that is not this JSON names no reason: the general words stand
      TraceLogger.instance.log(TraceLevel.debug, 'money', 'refusal detail unread', error: e, stackTrace: st);
      return null;
    }
  }
}
