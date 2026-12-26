// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the issuer does about the deposit of a quote. A write is never retried here: a lost answer is looked up in the
// quote before anything is offered, as the conversion does.
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../domain/customer_quote.dart';
import '../domain/quote_deposit.dart';
import 'customer_quote_commands.dart';

class QuoteDepositCommands {
  const QuoteDepositCommands(this._port, this._quotes);

  final QuoteDepositPort _port;
  final CustomerQuoteCommands _quotes;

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
      CommandDone() || CommandRefused(refusal: Refusal(cause: QuoteRefusal() || QuoteDepositRefusal())) => true,
      // the server undid it: there is no invoice to look for
      CommandUnreached(nothingDone: true) => true,
      _ => false,
    };
    return known ? outcome : lookAsked(workspaceId, quoteId, outcome);
  }

  /// Reads the deposit that stands on the quote: its invoice when there is one, otherwise [unknown] again. Never
  /// writes. A quote has at most one that stands, and none stood before this one was asked.
  Future<CommandOutcome<QuoteConverted>> lookAsked(
    String workspaceId,
    String quoteId,
    CommandOutcome<QuoteConverted> unknown,
  ) async => switch ((await _quotes.read(workspaceId, quoteId))?.deposit) {
    final deposit? => CommandDone(QuoteConverted(invoiceId: deposit.invoiceId, number: deposit.number, replayed: true)),
    null => unknown,
  };
}
