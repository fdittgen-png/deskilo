// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the issuer does about the deposit of a quote. A write is never retried here: a lost answer is looked up in the
// quote before anything is offered, as the conversion does.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/customer_order.dart';
import '../domain/customer_quote.dart';
import 'customer_order_commands.dart';
import 'customer_quote_commands.dart';

class QuoteDepositCommands {
  const QuoteDepositCommands(this._port, CustomerQuoteCommands quotes) : _quotes = quotes, _orders = null;

  /// The deposits asked of an order: the same steps, read back from the order itself.
  const QuoteDepositCommands.ofOrder(this._port, CustomerOrderCommands orders) : _quotes = null, _orders = orders;

  final QuoteDepositPort _port;
  final CustomerQuoteCommands? _quotes;
  final CustomerOrderCommands? _orders;

  /// Previews the deposit invoice [ask] makes on the accepted quote; nothing is issued, nothing numbered.
  Future<CommandOutcome<QuoteConversionPrep>> prepare(
    String workspaceId,
    String quoteId, {
    required DepositAsk ask,
    required DateTime dueOn,
  }) => runCommand(
    () => _port.prepare(workspaceId, quoteId, ask: ask, dueOn: dueOn),
    what: 'quote deposit not prepared',
  );

  /// Issues the prepared deposit once under [requestId].
  Future<CommandOutcome<QuoteConverted>> issue(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    final outcome = await runCommand(
      () => _port.issue(
        workspaceId,
        quoteId,
        draftRevision: draftRevision,
        requestId: requestId,
        reviewedDigest: reviewedDigest,
      ),
      what: 'quote deposit not issued',
    );
    final known = switch (outcome) {
      CommandDone() || CommandRefused(refusal: Refusal(cause: QuoteRefusal() || QuoteDepositRefusal() || OrderRefusal())) => true,
      // the server undid it: there is no invoice to look for
      CommandUnreached(nothingDone: true) => true,
      _ => false,
    };
    return known ? outcome : lookAsked(workspaceId, quoteId, outcome);
  }

  /// Reads the deposit that stands on the quote: its invoice when there is one, otherwise [unknown] again. Never
  /// writes. A quote has at most one that stands, and none stood before this one was asked; an order has at most one
  /// that is unpaid, and none was before this one was asked.
  Future<CommandOutcome<QuoteConverted>> lookAsked(
    String workspaceId,
    String quoteId,
    CommandOutcome<QuoteConverted> unknown,
  ) async => switch (await _asked(workspaceId, quoteId)) {
    (:final invoiceId, :final number) => CommandDone(QuoteConverted(invoiceId: invoiceId, number: number, replayed: true)),
    null => unknown,
  };

  /// The invoice of the deposit that was asked, as the document names it now; null when it names none.
  Future<({String invoiceId, String number})?> _asked(String workspaceId, String documentId) async {
    if (_orders case final orders?) {
      final deposit = (await orders.read(workspaceId, documentId))?.payment.deposits?.unpaid;
      return deposit == null ? null : (invoiceId: deposit.invoiceId, number: deposit.number);
    }
    final deposit = (await _quotes?.read(workspaceId, documentId))?.deposit;
    return deposit == null ? null : (invoiceId: deposit.invoiceId, number: deposit.number);
  }
}
