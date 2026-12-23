// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Settling an open class place, with recovery after a lost answer: one request id per intent (this place, this way), kept
// until the server has answered, so trying again gets the first answer and never charges or takes a class twice. An
// answer or a refusal ends the intent.
import 'dart:async' show TimeoutException;

import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/roster_payment.dart';

/// The outcome of a settlement.
sealed class PlaceSettleOutcome {
  const PlaceSettleOutcome();
}

/// The place is paid, by [paidBy].
final class PlaceSettled extends PlaceSettleOutcome {
  const PlaceSettled(this.paidBy);

  final PlacePaidBy paidBy;
}

/// The server refused, with [error]; nothing was charged and nothing taken.
final class PlaceSettleRefused extends PlaceSettleOutcome {
  const PlaceSettleRefused(this.error);

  final Object error;
}

/// The answer never came: nobody knows whether the place is paid, and trying again is safe.
final class PlaceSettleLost extends PlaceSettleOutcome {
  const PlaceSettleLost();
}

/// Sends settlements through [_port], one request id per place and way until it is answered.
class PlaceSettleCommands {
  PlaceSettleCommands(this._port, {this._newId = newRequestId, bool Function(Object)? isLost})
    : _isLost = isLost ?? _answerLost;

  final PlaceSettlementPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;
  final Map<String, String> _pending = {};

  /// A connection that broke, or an answer that took too long: the server may have settled the place all the same.
  static bool _answerLost(Object error) => error is TimeoutException || isTransientNetworkFailure(error);

  /// Settles [bookingId] by [how].
  Future<PlaceSettleOutcome> settle(String workspaceId, {required String bookingId, required SettleHow how}) async {
    final intent = '$bookingId:${how.wire}';
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      final paid = await _port.settle(workspaceId, requestId: id, bookingId: bookingId, how: how);
      _pending.remove(intent);
      return PlaceSettled(paid);
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        TraceLogger.instance.warn('sessions', 'the settlement of a place lost its answer', error: e, stackTrace: st);
        return const PlaceSettleLost();
      }
      TraceLogger.instance.warn('sessions', 'the settlement of a place was refused', error: e, stackTrace: st);
      _pending.remove(intent);
      return PlaceSettleRefused(e);
    }
  }
}
