// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invoicing the hire of a room, made once however often it is asked for. The request id is drawn at the first try and kept
// until the server has answered: a second tap waits for the same answer, and a try after a lost one is the same request.
import '../../../core/data/app_failure_from.dart' show runCommand;
import '../../../core/failure/app_failure.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../../money/domain/invoice_queries.dart';
import '../../money/domain/standalone_invoice.dart' show StandaloneIssued;
import '../domain/session_room_hire.dart';

/// The commands on the hire of rooms.
class SessionRoomHireCommands {
  SessionRoomHireCommands({required this._port, required this._queries, this._newId = newRequestId});

  /// Asked for at every command, so the ids kept here outlive a change of the open business.
  final SessionRoomHirePort Function() _port;
  final InvoiceQueries Function() _queries;
  final String Function() _newId;

  /// The request id of each reservation whose answer never came, by business and reservation.
  final Map<String, String> _pending = {};

  /// The answer each reservation being invoiced will have.
  final Map<String, Future<CommandOutcome<StandaloneIssued>>> _running = {};

  /// Invoices what [reservationId] owes now, or waits for the same answer when that is under way already.
  Future<CommandOutcome<StandaloneIssued>> invoice(String workspaceId, String reservationId) {
    final key = '$workspaceId:$reservationId';
    return _running[key] ??= _send(key, workspaceId, reservationId).whenComplete(() {
      // no value: a removed future returned here would be waited for by itself
      _running.remove(key)?.ignore();
    });
  }

  /// Sends the request of [key]; its id is given up only when the server has answered.
  Future<CommandOutcome<StandaloneIssued>> _send(String key, String workspaceId, String reservationId) async {
    final id = _pending[key] ??= _newId();
    final outcome = await runCommand(
      () => _port().invoice(workspaceId, reservationId: reservationId, requestId: id),
      what: 'the hire of a room was not invoiced',
    );
    if (outcome is CommandDone || outcome is CommandRefused) _pending.remove(key);
    return outcome;
  }

  /// The invoice the request of [reservationId] made whose answer was lost; null while it is not found. Nothing is sent.
  Future<StandaloneIssued?> look(String workspaceId, String reservationId) async {
    final key = '$workspaceId:$reservationId';
    final id = _pending[key];
    if (id == null) return null;
    try {
      final receipt = await _queries().invoiceCommandOutcome(workspaceId: workspaceId, requestId: id);
      final invoiceId = receipt.invoiceId;
      if (invoiceId == null) return null;
      // the receipt does not carry the number: the invoice itself does
      final invoices = await _queries().fetchInvoices(workspaceId);
      _pending.remove(key);
      return StandaloneIssued(
        invoiceId: invoiceId,
        number: invoices.where((i) => i.id == invoiceId).firstOrNull?.number,
        replayed: true,
      );
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'the invoice of a room hire could not be looked for', error: e, stackTrace: st);
      return null;
    }
  }
}
