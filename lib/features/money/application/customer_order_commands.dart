// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the one door for what an issuer does to a sales order. The
// server decides everything (who may, the revision, what is missing); the
// answer is a closed outcome the screen words. A write is never retried here: a
// lost answer is [CommandUnreached] and the screen reads the order again.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/customer_order.dart';

class CustomerOrderCommands {
  const CustomerOrderCommands(this._repository);

  final CustomerOrderRepository _repository;

  /// The order as the server answers it now, or null when it could not be read
  /// (the editor only reads it to keep the line identities across saves).
  Future<CustomerOrder?> read(String workspaceId, String orderId) async {
    try {
      return await _repository.orderById(workspaceId, orderId);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'an order could not be read back', error: e, stackTrace: st);
      return null;
    }
  }

  /// Creates an order ([orderId] null) or edits its working draft at [expectedVersion].
  Future<CommandOutcome<OrderSaved>> saveDraft(
    String workspaceId, {
    required OrderDraftInput input,
    String? orderId,
    int? expectedVersion,
  }) => runCommand(
    () => _repository.saveDraft(workspaceId, input: input, orderId: orderId, expectedVersion: expectedVersion),
    what: 'order draft not saved',
  );

  /// Freezes the draft revision: the first confirmation takes the order's number.
  Future<CommandOutcome<OrderConfirmed>> confirm(
    String workspaceId,
    String orderId, {
    required int revision,
    required int version,
  }) => runCommand(
    () => _repository.confirm(workspaceId, orderId, revision: revision, version: version),
    what: 'order not confirmed',
  );

  Future<CommandOutcome<OrderSaved>> amend(String workspaceId, String orderId) =>
      runCommand(() => _repository.amend(workspaceId, orderId), what: 'order not amended');

  Future<CommandOutcome<void>> cancel(String workspaceId, String orderId, {required String reason}) =>
      runCommand(() => _repository.cancel(workspaceId, orderId, reason: reason), what: 'order not cancelled');

  Future<CommandOutcome<void>> discardDraft(String workspaceId, String orderId) =>
      runCommand(() => _repository.discardDraft(workspaceId, orderId), what: 'order draft not discarded');

  /// #4623 SO2 -- the order of an accepted quote; asking again answers the order it has.
  Future<CommandOutcome<OrderFromQuote>> fromQuote(String workspaceId, String quoteId) =>
      runCommand(() => _repository.fromQuote(workspaceId, quoteId), what: 'order not made from the quote');
}
