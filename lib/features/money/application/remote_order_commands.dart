// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does with an order between this business and one on another server. Each command answers done, refused with
// the server's code, or not reached; after the last the same request id goes again, because the server may have done it.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/data/server_error.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/remote_order.dart';

/// Whether the server refused because an e-mail with the same order has no outcome yet.
bool orderEmailUnderWay(Object refusal) =>
    serverErrorCode(refusal) == DkCode.dkr19 && (serverErrorDetails(refusal) ?? '').contains('"email"');

/// The tables an answer to an order of the buyer changes, for what is read again.
const remotePurchaseTables = ['remote_orders', 'purchase_orders'];

/// The tables the supplier's answer changes.
const remoteSaleTables = ['remote_orders', 'customer_orders'];

/// Sending, taking back, choosing, confirming, declining, and looking at what does not fit.
class RemoteOrderCommands {
  const RemoteOrderCommands(this._repository);

  final RemoteOrderRepository _repository;

  /// Sends the draft [purchaseOrderId] to its supplier's server.
  Future<CommandOutcome<void>> send(String purchaseOrderId, String requestId) =>
      runCommand(() => _repository.send(purchaseOrderId, requestId), what: 'order not sent to another server');

  /// Takes the order [purchaseOrderId] back.
  Future<CommandOutcome<void>> withdraw(String purchaseOrderId) =>
      runCommand(() => _repository.withdraw(purchaseOrderId), what: 'order to another server not taken back');

  /// Says what the line [lineId] of [salesOrderId] means; without [itemId] it is sold as written.
  Future<CommandOutcome<void>> choose(String salesOrderId, String lineId, {String? itemId, String? variantId}) => runCommand(
    () => _repository.choose(salesOrderId, lineId, itemId: itemId, variantId: variantId),
    what: 'line of an order from another server not chosen',
  );

  /// Confirms [salesOrderId] with exactly the terms of [fingerprint].
  Future<CommandOutcome<void>> confirm(String salesOrderId, String fingerprint, String requestId) => runCommand(
    () => _repository.confirm(salesOrderId, fingerprint, requestId),
    what: 'order from another server not confirmed',
  );

  /// Declines [salesOrderId] with the [reason] the buyer reads.
  Future<CommandOutcome<void>> decline(String salesOrderId, String reason, String requestId) => runCommand(
    () => _repository.decline(salesOrderId, reason.trim(), requestId),
    what: 'order from another server not declined',
  );

  /// Says that somebody looked at the order [id].
  Future<CommandOutcome<void>> seen(String id) =>
      runCommand(() => _repository.seen(id), what: 'order with another server not marked as looked at');
}
