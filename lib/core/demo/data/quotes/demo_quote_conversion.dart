// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 / #4718 -- an accepted quote becomes its invoice: prepared (the real invoice of the accepted lines,
// previewed against what was accepted, when the space's money issues it), then converted once, a replay answering
// the same invoice. A quote with an order that stands is invoiced from that order, never here (1120).
import 'demo_quote_book.dart';
import 'demo_quote_records.dart';
import 'demo_quotes_domain.dart';

class DemoQuoteConversion {
  DemoQuoteConversion(this._b);

  final DemoQuoteBook _b;

  DemoQuote _accepted(String workspaceId, String quoteId) {
    final q = _b.find(workspaceId, quoteId);
    if (q.status != QuoteStatus.accepted || _b.hasOrder(workspaceId, quoteId)) {
      throw const QuoteRefusal(QuoteRefusalKind.state);
    }
    return q;
  }

  Future<QuoteConversionPrep> prepare(
    String workspaceId,
    String quoteId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  }) async {
    final q = _accepted(workspaceId, quoteId);
    final accepted = q.revisions.firstWhere(
      (r) => r.revision == q.decision!.revision,
    );
    final commands = _b.invoicing;
    if (commands != null) {
      return _preview(commands, workspaceId, q, accepted, (
        service: serviceDate,
        due: dueOn,
      ));
    }
    return QuoteConversionPrep(
      draftRevision: 1,
      missing: dueOn.isBefore(serviceDate) ? const ['due_on'] : const [],
      acceptedTotalCents: accepted.totalCents,
      wouldBeTotalCents: accepted.totalCents,
      currency: _b.currency,
      contextChanged: false,
      reviewDigest: 'demo-${q.id}-${accepted.totalCents}',
    );
  }

  /// The real invoice of the accepted lines, previewed against what was accepted.
  Future<QuoteConversionPrep> _preview(
    StandaloneInvoiceCommands commands,
    String workspaceId,
    DemoQuote q,
    DemoQuoteRevision accepted,
    ({DateTime service, DateTime due}) on,
  ) async {
    final saved = await commands.saveDraft(
      workspaceId: workspaceId,
      draft: StandaloneDraft(
        draftId: q.conversionDraftId,
        revision: q.conversionRevision,
        subjectMemberId: q.subjectId,
        serviceDate: on.service,
        dueOn: on.due,
        buyerReference: accepted.buyerReference,
        purchaseOrder: accepted.purchaseOrder,
        lines: accepted.lines,
        terms: DocumentTerms(accepted.termsProfileId),
      ),
    );
    q
      ..conversionDraftId = saved.draftId
      ..conversionRevision = saved.revision;
    final preview = await commands.preview(
      workspaceId: workspaceId,
      draftId: saved.draftId,
      revision: saved.revision,
    );
    final changed =
        preview.missing.isEmpty && preview.totalCents != accepted.totalCents;
    q.conversionDigest = changed ? 'demo-${q.id}-${preview.totalCents}' : '';
    return QuoteConversionPrep(
      draftRevision: saved.revision,
      missing: preview.missing,
      acceptedTotalCents: accepted.totalCents,
      wouldBeTotalCents: preview.totalCents,
      currency: preview.currency.isEmpty ? _b.currency : preview.currency,
      contextChanged: changed,
      reviewDigest: q.conversionDigest ?? '',
    );
  }

  Future<QuoteConverted> convert(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    final done = _b.find(workspaceId, quoteId);
    if (done.invoiceId case final invoice?) {
      return QuoteConverted(
        invoiceId: invoice,
        number: done.invoiceNumber,
        replayed: true,
      );
    }
    final q = _accepted(workspaceId, quoteId);
    final commands = _b.invoicing;
    if (commands == null) {
      q
        ..status = QuoteStatus.converted
        ..invoiceId = 'demo-quote-invoice-${q.id}'
        ..invoiceNumber = _b.newInvoiceNumber();
      return QuoteConverted(
        invoiceId: q.invoiceId!,
        number: q.invoiceNumber,
        replayed: false,
      );
    }
    final draftId = q.conversionDraftId;
    if (draftId == null) throw const QuoteRefusal(QuoteRefusalKind.state);
    final digest = q.conversionDigest ?? '';
    if (digest.isNotEmpty && reviewedDigest != digest) {
      throw QuoteRefusal(QuoteRefusalKind.needsReview, detail: digest);
    }
    final issued = await commands.issue(
      workspaceId: workspaceId,
      draftId: draftId,
      revision: draftRevision,
      requestId: requestId,
    );
    q
      ..status = QuoteStatus.converted
      ..invoiceId = issued.invoiceId
      ..invoiceNumber = issued.number;
    return QuoteConverted(
      invoiceId: issued.invoiceId,
      number: issued.number,
      replayed: false,
    );
  }
}
