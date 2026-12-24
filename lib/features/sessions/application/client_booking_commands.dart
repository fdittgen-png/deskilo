// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Booking a client into a class, with recovery after a lost answer: one request id per intent (this client, this class),
// kept until the server has answered. Sent again, the server answers the first booking instead of booking twice.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/client_booking.dart';
import '../domain/session_clients.dart';

/// How a booking for a client ended.
sealed class ClientBookingOutcome {
  const ClientBookingOutcome();
}

/// The server answered.
final class ClientBookingDone extends ClientBookingOutcome {
  const ClientBookingDone(this.answer);

  final ClientBookingAnswer answer;
}

/// The server refused, for the reason [error] names.
final class ClientBookingRefused extends ClientBookingOutcome {
  const ClientBookingRefused(this.error);

  final Object error;
}

/// The answer never came: the same command can be sent again safely.
final class ClientBookingLost extends ClientBookingOutcome {
  const ClientBookingLost(this.error);

  final Object error;
}

/// Sends the desk's bookings for clients.
class ClientBookingCommands {
  ClientBookingCommands(this._port, {this._newId = newRequestId, bool Function(Object)? isLost})
    : _isLost = isLost ?? leftOutcomeUnknown;

  final ClientBookingPort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// The request id of each intent still waiting for its answer.
  final Map<String, String> _pending = {};

  /// Books [client] into [sessionId].
  Future<ClientBookingOutcome> book(
    String workspaceId, {
    required String sessionId,
    required ClientChoice client,
  }) async {
    final intent = '$workspaceId:$sessionId:${client.intent}';
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      final answer = await _port.book(workspaceId, requestId: id, sessionId: sessionId, client: client);
      _pending.remove(intent);
      return ClientBookingDone(answer);
    } on Object catch (e, st) {
      final lost = _isLost(e) || staysUnknown(e, earlier: again);
      TraceLogger.instance.warn(
        'sessions',
        lost ? 'a booking for a client lost its answer' : 'a booking for a client was refused',
        error: e,
        stackTrace: st,
      );
      if (lost) return ClientBookingLost(e);
      _pending.remove(intent);
      return ClientBookingRefused(e);
    }
  }
}
