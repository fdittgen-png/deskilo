// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 / #4718 -- a quote's life before its decision, by the server's rules: a draft has no amounts (its number it
// takes when it is created, #4996), a send freezes the revision, an amendment is another revision, a stale version is
// refused; a sent quote may be cancelled, a never-sent draft discarded.
import '../demo_document_charges.dart';
import '../demo_document_handover.dart' show DemoLineAddresses;
import '../demo_line_prices.dart';
import '../money/standalone/demo_goods_abroad.dart';
import 'demo_quote_book.dart';
import 'demo_quote_records.dart';
import 'demo_quote_rules.dart';
import 'demo_quotes_domain.dart';

class DemoQuoteDrafting {
  DemoQuoteDrafting(this._b);

  final DemoQuoteBook _b;

  Future<QuoteSaved> save(
    String workspaceId,
    QuoteDraftInput input, {
    String? quoteId,
    int? expectedVersion,
  }) async {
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
    if (quoteId == null) {
      final sent = input.header ?? const QuoteHeader();
      demoQuoteLinesDated(input.lines, sent, on);
      _checkCharges(
        (workspaceId: workspaceId, subjectId: input.subjectId, header: sent.toWire(), stored: const []),
        input.lines,
      );
    }
    final q = quoteId == null
        ? (_b.newQuote(input.subjectId)
            ..revisions.add(DemoQuoteRevision(1, on, until, const [])))
        : _b.find(workspaceId, quoteId);
    final rev = q.revisions.last;
    if (rev.sent) throw const QuoteRefusal(QuoteRefusalKind.state);
    if (quoteId != null && expectedVersion != rev.version) {
      throw const QuoteRefusal(QuoteRefusalKind.stale);
    }
    // as the server: a header sent replaces the stored day and is merged key by key, none sent keeps the stored one
    final header = _b.headerStored(workspaceId, q.subjectId, input.header, rev.header, isNew: quoteId == null);
    // checked before anything is written, so a refused save leaves the draft as it was
    final dated = demoQuoteLinesDated(input.lines, header, on);
    // as the server: each line keeps the address it had unless another is chosen for it
    final addressed =
        _b.handover?.linesStored(
          (workspaceId: workspaceId, subjectId: q.subjectId, header: header.handover.toWire()),
          _b.withIds(dated),
          before: rev.lines,
          refuse: (fact) => throw QuoteRefusal(QuoteRefusalKind.incomplete, missing: [fact]),
        ) ??
        _b.withIds(dated);
    // as the server: each line takes its configured price for the quote's customer and date
    final priced = await demoLinesPriced(
      _b.linePrices,
      sent: addressed,
      stored: rev.lines,
      document: _priced(workspaceId, q, on),
    );
    final variantsOpen = await demoVariantsOpen(_b.linePrices, workspaceId, priced);
    final charged = (workspaceId: workspaceId, subjectId: q.subjectId, header: header.toWire(), stored: rev.lines);
    _checkCharges(charged, priced);
    final lines = _b.withIds(await _b.charges?.kept(charged, priced, currency: _b.currency) ?? priced);
    rev
      ..issuedOn = on
      ..header = header
      ..validUntil = until
      ..buyerReference = input.buyerReference
      ..purchaseOrder = input.purchaseOrder
      ..notes = input.notes
      ..lines = lines
      ..variantsOpen = variantsOpen;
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
      missing: demoLinesMissing(rev.lines, variantsOpen: rev.variantsOpen),
    );
  }

  /// Refuses a save of [document] whose [lines] hold a charge a person typed where none may stand.
  void _checkCharges(DemoChargedDocument document, List<StandaloneLine> lines) {
    final refused = _b.charges?.refused(document, lines) ?? const <String>[];
    if (refused.isNotEmpty) throw QuoteRefusal(QuoteRefusalKind.incomplete, missing: refused);
  }

  /// What the lines of [q] are priced for on [on]: a quote is in the business's currency, and nobody accepted it yet.
  DemoPricedDocument _priced(String workspaceId, DemoQuote q, DateTime on) => (
    workspaceId: workspaceId,
    memberId: q.subjectId,
    on: on,
    currency: null,
    acceptedOf: (_) => null,
    inForce: const [],
    // a quote has no discount of its own
    discount: null,
    discountWas: null,
  );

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

  Future<QuoteSent> send(
    String workspaceId,
    String quoteId, {
    required int revision,
    required int version,
  }) async {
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
    final missing = [
      ...DemoGoodsAbroad.missing(_b.abroad?.answer(workspaceId, DemoQuoteBook.goodsOf(q, rev))),
      ...demoLinesMissing(rev.lines, variantsOpen: rev.variantsOpen),
    ];
    if (missing.isNotEmpty) throw QuoteRefusal(QuoteRefusalKind.incomplete, missing: missing);
    // as the server: a configured price that moved since the draft was saved is seen before it is offered
    final moved = await demoPricesMoved(_b.linePrices, rev.lines, document: _priced(workspaceId, q, rev.issuedOn));
    if (moved.isNotEmpty) throw QuoteRefusal(QuoteRefusalKind.pricesChanged, missing: moved);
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
