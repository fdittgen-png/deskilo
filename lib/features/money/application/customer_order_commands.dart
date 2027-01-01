// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the one door for what an issuer does to a sales order. The
// server decides everything (who may, the revision, what is missing); the
// answer is a closed outcome the screen words. A write is never retried here: a
// lost answer is [CommandUnreached] and the screen reads the order again; a new
// order, which has no page to read yet, is asked for by its request at the next
// save ([FirstSave]).
import '../../../core/backend/open_requests.dart';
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

  /// Creates an order ([orderId] null), once however often [first] has to ask for it, or edits its working draft at
  /// [expectedVersion].
  Future<CommandOutcome<OrderSaved>> saveDraft(
    String workspaceId, {
    required OrderDraftInput input,
    required FirstSave<OrderDraftInput, OrderSaved> first,
    String? orderId,
    int? expectedVersion,
  }) => runCommand(
    () => orderId == null
        ? first.save(
            input,
            make: (input, requestId) => _repository.saveDraft(workspaceId, input: input.madeBy(requestId)),
            change: (input, made) =>
                _repository.saveDraft(workspaceId, input: input, orderId: made.orderId, expectedVersion: made.version),
          )
        : _repository.saveDraft(workspaceId, input: input, orderId: orderId, expectedVersion: expectedVersion),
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

  /// Closes the rest of [orderId], read at [revision], with [reason], at the total [totalMinor] the person saw.
  Future<CommandOutcome<void>> closeRest(
    String workspaceId,
    String orderId, {
    required int revision,
    required String reason,
    required String requestId,
    required int totalMinor,
  }) => runCommand(
    () => _repository.closeRest(
      workspaceId,
      orderId,
      revision: revision,
      reason: reason,
      requestId: requestId,
      totalMinor: totalMinor,
    ),
    what: 'order rest not closed',
  );

  Future<CommandOutcome<void>> discardDraft(String workspaceId, String orderId) =>
      runCommand(() => _repository.discardDraft(workspaceId, orderId), what: 'order draft not discarded');

  /// Sets the ship days the seller promises at their [expectedVersion], with no new revision; answers the new version.
  Future<CommandOutcome<int>> setShipDates(
    String workspaceId,
    String orderId, {
    required int expectedVersion,
    required OrderShipDatesInput input,
  }) => runCommand(
    () => _repository.setShipDates(workspaceId, orderId, expectedVersion: expectedVersion, input: input),
    what: 'order ship days not set',
  );

  /// Records money received before the order is invoiced; the same [requestId] records it once.
  Future<CommandOutcome<String>> recordPayment(
    String workspaceId,
    String orderId, {
    required OrderPaymentInput input,
    required String requestId,
  }) => runCommand(
    () => _repository.recordPayment(workspaceId, orderId, input: input, requestId: requestId),
    what: 'order payment not recorded',
  );

  /// What a payment of [amountMinor] that came in on [paidOn] would make: its deposit invoice, what is missing for it, or
  /// none.
  Future<CommandOutcome<PaymentDeposit>> paymentDeposit(
    String workspaceId,
    String orderId, {
    required int amountMinor,
    required DateTime paidOn,
  }) => runCommand(
    () => _repository.paymentDeposit(workspaceId, orderId, amountMinor: amountMinor, paidOn: paidOn),
    what: 'deposit of an order payment not read',
  );

  /// Makes the deposit invoice the payment [paymentId] is still missing; asked twice, it is made once.
  Future<CommandOutcome<PaymentDeposit>> makeDeposit(String workspaceId, String orderId, {required String paymentId}) =>
      runCommand(
        () => _repository.makeDeposit(workspaceId, orderId, paymentId: paymentId),
        what: 'deposit of an order payment not made',
      );

  /// #4623 SO2 -- the order of an accepted quote; asking again answers the order it has.
  Future<CommandOutcome<OrderFromQuote>> fromQuote(String workspaceId, String quoteId) =>
      runCommand(() => _repository.fromQuote(workspaceId, quoteId), what: 'order not made from the quote');

  /// #4623 SO3 -- the invoice of a confirmed order for the dates, previewed; nothing is issued.
  Future<CommandOutcome<QuoteConversionPrep>> prepareInvoice(
    String workspaceId,
    String orderId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  }) => runCommand(
    () => _repository.prepareInvoice(workspaceId, orderId, serviceDate: serviceDate, dueOn: dueOn),
    what: 'order invoice not prepared',
  );

  /// Issues the order's one invoice. A lost answer is looked up in the order itself before anything is offered.
  Future<CommandOutcome<QuoteConverted>> invoice(
    String workspaceId,
    String orderId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    final outcome = await runCommand(
      () => _repository.invoice(
        workspaceId,
        orderId,
        draftRevision: draftRevision,
        requestId: requestId,
        reviewedDigest: reviewedDigest,
      ),
      what: 'order not invoiced',
    );
    // Done, or refused by the order's own rules: the answer is known. Anything else may have invoiced it: the order says.
    final known = switch (outcome) {
      CommandDone() => true,
      CommandRefused(refusal: Refusal(cause: OrderRefusal())) => true,
      // the server undid it: there is no invoice to look for
      CommandUnreached(nothingDone: true) => true,
      _ => false,
    };
    return known ? outcome : lookInvoiced(workspaceId, orderId, outcome);
  }

  /// Reads the order's own record of its invoice: the invoice when there is one, otherwise [unknown] again. Never writes.
  Future<CommandOutcome<QuoteConverted>> lookInvoiced(
    String workspaceId,
    String orderId,
    CommandOutcome<QuoteConverted> unknown,
  ) async {
    final now = (await read(workspaceId, orderId))?.invoice;
    return now == null
        ? unknown
        : CommandDone(QuoteConverted(invoiceId: now.id, number: now.number, replayed: true));
  }
}
