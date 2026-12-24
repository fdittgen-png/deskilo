// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business cancels a booking from its sheet, with recovery after a lost answer: one request id per intent (this
// booking), kept until the server has answered, so a resend gets the first answer and never cancels or compensates
// twice. An answer or a refusal ends the intent.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/business_cancel.dart';

/// The outcome of the business's cancellation: done with the server's answer, refused with its error, or lost when the
/// answer never came (sending again is safe).
sealed class BusinessCancelOutcome {
  const BusinessCancelOutcome();
}

/// The booking is cancelled by the business, with what the server answered.
final class BusinessCancelDone extends BusinessCancelOutcome {
  const BusinessCancelDone(this.answer);

  final BusinessCancelAnswer answer;
}

/// The server refused; the error is worded by the sessions' refusal table.
final class BusinessCancelRefused extends BusinessCancelOutcome {
  const BusinessCancelRefused(this.error);

  final Object error;
}

/// The answer never came: the same request id is sent again on the next try.
final class BusinessCancelLost extends BusinessCancelOutcome {
  const BusinessCancelLost(this.error);

  final Object error;
}

/// Sends the business's cancellations through [_port], one request id per booking until it is answered.
class BusinessCancelCommands {
  BusinessCancelCommands(this._port, {this._newId = newRequestId, bool Function(Object)? isLost})
    : _isLost = isLost ?? leftOutcomeUnknown;

  final BusinessCancelPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;
  final Map<String, String> _pending = {};

  /// Cancels [bookingId] as the business, with [compensationMinor] on arrhes (0 for none). A resend after a lost answer
  /// keeps the first request id, so the server answers what it did then, whatever amount is sent again.
  Future<BusinessCancelOutcome> cancel(String workspaceId, {required String bookingId, required int compensationMinor}) async {
    final again = _pending.containsKey(bookingId);
    final id = _pending[bookingId] ??= _newId();
    try {
      final answer = await _port.cancel(
        workspaceId,
        requestId: id,
        bookingId: bookingId,
        compensationMinor: compensationMinor,
      );
      _pending.remove(bookingId);
      return BusinessCancelDone(answer);
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        TraceLogger.instance.warn('sessions', 'a cancellation by the business lost its answer', error: e, stackTrace: st);
        return BusinessCancelLost(e);
      }
      TraceLogger.instance.warn('sessions', 'a cancellation by the business was refused', error: e, stackTrace: st);
      _pending.remove(bookingId);
      return BusinessCancelRefused(e);
    }
  }
}
