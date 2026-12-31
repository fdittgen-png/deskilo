// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An accepted quote of the Demo set aside, with the server's refusals in the server's order (set_aside_customer_quote_v1).
import '../money/demo_standalone_invoice_commands.dart';
import 'demo_quote_book.dart';
import 'demo_quote_records.dart';
import 'demo_quotes_domain.dart';

/// Sets the quotes of a Demo space aside.
class DemoQuoteSettingAside {
  DemoQuoteSettingAside(this._b, {required this.depositDraftOf, required this.forgetDepositDraft});

  final DemoQuoteBook _b;

  /// The draft a deposit of the quote was prepared with and not issued; null without one.
  final String? Function(String quoteId) depositDraftOf;

  /// Lets go of that draft.
  final void Function(String quoteId) forgetDepositDraft;

  /// Sets the quote aside for [reason]; its unfinished invoices go with it only when [dropDrafts] says so. The first reason
  /// stands when it is asked again.
  Future<void> setAside(String workspaceId, String quoteId, String reason, {required bool dropDrafts}) async {
    final q = _b.find(workspaceId, quoteId);
    if (q.setAside != null) return;
    if (q.status != QuoteStatus.accepted && q.status != QuoteStatus.converted) {
      throw const QuoteRefusal(QuoteRefusalKind.state);
    }
    final why = reason.trim();
    if (why.isEmpty || why.runes.length > 500) {
      throw const QuoteRefusal(QuoteRefusalKind.incomplete, missing: ['reason']);
    }
    if (await _madeFrom(workspaceId, q) case final kept?) throw kept;
    final drafts = _drafts(q);
    if (drafts.isNotEmpty && !dropDrafts) {
      throw const QuoteRefusal(QuoteRefusalKind.kept, kept: QuoteKeptBy.draft);
    }
    if (_b.invoicing case final DemoStandaloneInvoiceCommands commands) drafts.forEach(commands.drafts.remove);
    forgetDepositDraft(q.id);
    q
      ..conversionDraftId = null
      ..conversionRevision = null
      ..conversionDigest = null
      ..status = QuoteStatus.cancelled
      ..setAside = QuoteSetAside(at: _b.now(), reason: why);
  }

  /// What was made from [q] and still stands, the first thing found; null when nothing does.
  Future<QuoteRefusal?> _madeFrom(String workspaceId, DemoQuote q) async {
    if (q.invoiceId case final id?) return demoQuoteKept(QuoteKeptBy.invoice, id);
    final order = _b.orderOf(workspaceId, q.id);
    if (order != null && order.status != 'cancelled') return demoQuoteKept(QuoteKeptBy.order, order.id);
    if (_b.invoicing case final DemoStandaloneInvoiceCommands commands) {
      final deposit = commands.deposits.standingOf(orderId: order?.id, quoteId: q.id).firstOrNull;
      if (deposit != null) return demoQuoteKept(QuoteKeptBy.deposit, deposit.invoiceId);
    }
    return _b.keptElsewhere(workspaceId, q.id);
  }

  /// The invoices of [q] that were begun and not issued.
  List<String> _drafts(DemoQuote q) => [?q.conversionDraftId, ?depositDraftOf(q.id)];
}

/// The refusal to set a quote aside because of [by], the document [id] when it has a page.
QuoteRefusal demoQuoteKept(QuoteKeptBy by, [String? id]) => QuoteRefusal(QuoteRefusalKind.kept, kept: by, keptId: id);
