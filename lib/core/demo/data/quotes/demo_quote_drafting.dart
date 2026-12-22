// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 / #4718 -- a quote's life before its decision, by the server's rules: a draft has no amounts (its number it
// takes when it is created, #4996), a send freezes the revision, an amendment is another revision, a stale version is
// refused; a sent quote may be cancelled, a never-sent draft discarded.
import 'demo_quote_book.dart';
import 'demo_quote_records.dart';
import 'demo_quote_rules.dart';
import 'demo_quotes_domain.dart';

class DemoQuoteDrafting {
  DemoQuoteDrafting(this._b);

  final DemoQuoteBook _b;

  QuoteSaved save(
    String workspaceId,
    QuoteDraftInput input, {
    String? quoteId,
    int? expectedVersion,
  }) {
    final on = input.issuedOn ?? demoQuoteDay(_b.now());
    final rules = _b.validity();
    final until = input.validUntil ?? rules.defaultEnd(on);
    if (!rules.allows(on, until)) {
      throw const QuoteRefusal(
        QuoteRefusalKind.incomplete,
        missing: ['valid_until'],
      );
    }
    // a new quote is checked before it takes its number, so a refused one leaves no gap in the series
    if (quoteId == null) demoQuoteLinesDated(input.lines, input.header ?? const QuoteHeader(), on);
    final q = quoteId == null
        ? (_b.newQuote(input.subjectId)
            ..revisions.add(DemoQuoteRevision(1, on, until, const [])))
        : _b.find(workspaceId, quoteId);
    final rev = q.revisions.last;
    if (rev.sent) throw const QuoteRefusal(QuoteRefusalKind.state);
    if (quoteId != null && expectedVersion != rev.version) {
      throw const QuoteRefusal(QuoteRefusalKind.stale);
    }
    // as the server: a header sent replaces the stored day, none sent keeps it
    final header = input.header ?? rev.header;
    // checked before anything is written, so a refused save leaves the draft as it was
    final lines = demoQuoteLinesDated(input.lines, header, on);
    rev
      ..issuedOn = on
      ..header = header
      ..validUntil = until
      ..buyerReference = input.buyerReference
      ..purchaseOrder = input.purchaseOrder
      ..notes = input.notes
      ..lines = _b.withIds(lines);
    if (input.terms case final terms?) rev.termsProfileId = terms.profileId;
    if (quoteId == null) {
      _b.of(workspaceId).add(q);
    } else {
      rev.version++;
    }
    return QuoteSaved(
      quoteId: q.id,
      revision: rev.revision,
      version: rev.version,
    );
  }

  QuoteSaved amend(String workspaceId, String quoteId) {
    final q = _b.find(workspaceId, quoteId);
    if (q.status != QuoteStatus.sent || !q.revisions.last.sent) {
      throw const QuoteRefusal(QuoteRefusalKind.state);
    }
    final last = q.revisions.last;
    final next =
        DemoQuoteRevision(
            last.revision + 1,
            last.issuedOn,
            last.validUntil,
            last.lines,
            notes: last.notes,
          )
          ..buyerReference = last.buyerReference
          ..purchaseOrder = last.purchaseOrder
          ..termsProfileId = last.termsProfileId
          ..header = last.header;
    q.revisions.add(next);
    return QuoteSaved(
      quoteId: q.id,
      revision: next.revision,
      version: next.version,
    );
  }

  QuoteSent send(
    String workspaceId,
    String quoteId, {
    required int revision,
    required int version,
  }) {
    final q = _b.find(workspaceId, quoteId);
    final rev = q.revisions.where((r) => r.revision == revision).firstOrNull;
    if (rev == null) throw const QuoteRefusal(QuoteRefusalKind.state);
    if (rev.sent) {
      return QuoteSent(
        quoteId: q.id,
        reference: q.reference ?? '',
        revision: revision,
        replayed: true,
      );
    }
    if (rev.version != version) {
      throw const QuoteRefusal(QuoteRefusalKind.stale);
    }
    if (!demoQuoteLinesComplete(rev.lines)) {
      throw const QuoteRefusal(
        QuoteRefusalKind.incomplete,
        missing: ['line_1'],
      );
    }
    for (final earlier in q.revisions.where((r) => r.sent)) {
      earlier.superseded = true;
    }
    _b.freeze(workspaceId, q, rev);
    q
      ..reference ??= _b.newReference()
      ..status = QuoteStatus.sent;
    return QuoteSent(
      quoteId: q.id,
      reference: q.reference!,
      revision: revision,
      replayed: false,
    );
  }

  void cancel(String workspaceId, String quoteId) {
    final q = _b.find(workspaceId, quoteId);
    if (q.status != QuoteStatus.sent) {
      throw const QuoteRefusal(QuoteRefusalKind.state);
    }
    q.status = QuoteStatus.cancelled;
  }

  void discard(String workspaceId, String quoteId) {
    final q = _b.find(workspaceId, quoteId);
    if (q.status != QuoteStatus.draft || q.revisions.any((r) => r.sent)) {
      throw const QuoteRefusal(QuoteRefusalKind.state);
    }
    _b.of(workspaceId).remove(q);
  }
}
