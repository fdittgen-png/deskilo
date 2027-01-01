// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- a customer quote as the server answers it: a quote with its
// revisions (a sent revision is its frozen content, never changed), the
// issuer's recorded decision and the one conversion into an invoice. Nothing
// here computes an amount: a draft has no total, a sent revision carries the
// totals the real issuer froze, and expiry is the server's derived answer.
import 'dart:convert';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'customer_quote_header.dart';
import 'customer_quote_lines.dart';
import 'goods_abroad.dart';
import 'quote_conversion.dart';
import 'quote_decision.dart';
import 'quote_deposit.dart';
import 'standalone_invoice.dart';

export 'customer_quote_header.dart';
export 'document_handover.dart';
export 'quote_conversion.dart';
export 'quote_decision.dart';
export 'quote_deposit.dart';
export 'quote_refusal.dart';

/// Where a quote stands. A quote with anything sent is never deleted.
enum QuoteStatus {
  draft,
  sent,
  accepted,
  declined,
  cancelled,
  converted;

  static QuoteStatus? of(String wire) {
    for (final s in values) {
      if (s.name == wire) return s;
    }
    return null;
  }
}

/// The totals a sent revision froze (from the real invoice issuer's dry run): the total, VAT included, and what VAT is in
/// it.
@immutable
class QuoteTotals {
  const QuoteTotals({required this.totalCents, required this.currency, this.vatTotals = const []});

  factory QuoteTotals.fromJson(JsonReader r) => QuoteTotals(
    totalCents: r.integer('total_cents'),
    currency: r.stringOr('currency'),
    vatTotals: r.objects('vat_totals', (v) => InvoiceVatTotal.fromJson(v.json)),
  );

  final int totalCents;
  final String currency;

  /// The VAT per rate and category; empty when the server named none.
  final List<InvoiceVatTotal> vatTotals;

  /// Whether there is VAT in the total: not for a business that charges none, nor where the server named none.
  bool get hasVat => vatTotals.any((t) => t.vatCents != 0);

  /// The total without its VAT.
  int get netCents => vatTotals.fold(totalCents, (left, t) => left - t.vatCents);
}

/// One revision of a quote: the working draft (editable at its version) or a
/// sent one (frozen: the lines are its snapshot).
@immutable
class QuoteRevision {
  const QuoteRevision({
    required this.revision,
    required this.sent,
    required this.draftVersion,
    required this.issuedOn,
    required this.validUntil,
    required this.buyerReference,
    required this.purchaseOrder,
    required this.notes,
    required this.lines,
    required this.totals,
    required this.contentDigest,
    required this.superseded,
    this.amounts = const [],
    this.frozen = const [],
    this.paymentTermProfileId,
    this.header = const QuoteHeader(),
    this.goodsAbroad,
    this.missing = const [],
  });

  factory QuoteRevision.fromJson(JsonReader r) {
    final sent = r.stringOr('status') == 'sent';
    // A SENT revision is the invoice line snapshot the issuer froze, decoded
    // once by the package; the working draft keeps the lines as entered.
    final frozen = sent
        ? [
            for (final (i, l) in r.objects('lines', (row) => invoiceLineFromSnapshot(row.json)).indexed)
              requireFrozenLine(l, i),
          ]
        : const <InvoiceLine>[];
    return QuoteRevision(
    revision: r.integer('revision'),
    sent: sent,
    draftVersion: r.integer('draft_version'),
    issuedOn: DateTime.parse(r.string('issued_on')),
    validUntil: DateTime.parse(r.string('valid_until')),
    buyerReference: r.stringOr('buyer_reference'),
    purchaseOrder: r.stringOr('purchase_order'),
    notes: r.stringOr('notes'),
    lines: revisionLinesOf(r, sent ? frozen : null),
    // What each frozen line comes to, in the order of [lines]; none for a draft.
    amounts: [for (final l in frozen) QuoteLineAmounts.of(l)],
    frozen: frozen,
    totals: r.objectOrNull('totals') == null
        ? null
        : QuoteTotals.fromJson(r.objectOrNull('totals')!),
    contentDigest: r.stringOr('content_digest'),
    superseded: r.isTrue('superseded'),
    paymentTermProfileId: r.stringOrNull('payment_term_profile_id'),
    header: QuoteHeader.fromJson(r.raw('header')),
    goodsAbroad: GoodsAbroad.of(r.raw('goods_abroad')),
    missing: r.strings('missing'),
  );
  }

  /// What an unfinished draft lacks, by the server's names (`line_1_unit_price`); the places follow [lines].
  final List<String> missing;

  final int revision;

  /// True for a sent (frozen) revision, false for the working draft.
  final bool sent;

  /// The version an edit of the working draft names; the server refuses a stale one.
  final int draftVersion;
  final DateTime issuedOn;
  final DateTime validUntil;
  final String buyerReference;
  final String purchaseOrder;
  final String notes;
  final List<StandaloneLine> lines;

  /// What each line of a sent revision comes to (same order as [lines]).
  final List<QuoteLineAmounts> amounts;

  /// The lines as the server froze them (a sent revision; none for a draft).
  final List<InvoiceLine> frozen;

  /// Null for a draft: its amounts exist only once the revision is sent.
  final QuoteTotals? totals;
  final String contentDigest;

  /// A newer revision was sent after this one.
  final bool superseded;

  /// #4712 -- the payment-term profile the revision names; null: the customer's.
  final String? paymentTermProfileId;

  /// The revision's header store: the day the customer wants the goods by, how they change hands and where they go.
  /// Frozen with a sent revision.
  final QuoteHeader header;

  /// What can be invoiced of the goods and what is missing; null without goods and from a server that does not say it.
  final GoodsAbroad? goodsAbroad;
}

/// #4623 SO2 -- the order made from a quote: its number once confirmed, and whether it was cancelled.
@immutable
class QuoteOrder {
  const QuoteOrder({required this.id, required this.reference, required this.cancelled});

  final String id;

  /// Null while the order is a draft.
  final String? reference;
  final bool cancelled;
}

/// A quote with its revisions, the recorded decision and the conversion.
@immutable
class CustomerQuote {
  const CustomerQuote({
    required this.id,
    required this.subjectId,
    required this.reference,
    required this.status,
    required this.expired,
    required this.revisions,
    required this.decision,
    required this.invoiceId,
    this.order,
    this.deposit,
    this.setAside,
    this.serverSetsAside = false,
  });

  factory CustomerQuote.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'customer quote');
    final status = QuoteStatus.of(r.string('status'));
    if (status == null) {
      throw FormatException('unknown quote status: ${r.string('status')}');
    }
    final conversion = r.objectOrNull('conversion');
    final decision = r.objectOrNull('decision');
    return CustomerQuote(
      id: r.string('quote_id'),
      subjectId: r.string('subject_id'),
      reference: r.stringOrNull('reference'),
      status: status,
      expired: r.isTrue('expired'),
      revisions: r.objects('revisions', QuoteRevision.fromJson),
      decision: decision == null ? null : QuoteDecision.fromJson(decision),
      invoiceId: conversion?.stringOrNull('invoice_id'),
      order: switch (r.objectOrNull('order')) {
        final o? => QuoteOrder(
          id: o.string('order_id'),
          reference: o.stringOrNull('reference'),
          cancelled: o.stringOr('status') == 'cancelled',
        ),
        null => null,
      },
      deposit: QuoteDeposit.maybeFromJson(r.objectOrNull('deposit')),
      setAside: switch (r.objectOrNull('set_aside')) {
        final aside? => QuoteSetAside.fromJson(aside),
        null => null,
      },
      serverSetsAside: r.json.containsKey('set_aside'),
    );
  }

  final String id;

  /// The billing customer (the financial subject) the offer is made to.
  final String subjectId;

  /// #4996 — taken when the quote is created; null only from a server before 1160.
  final String? reference;
  final QuoteStatus status;

  /// An unaccepted offer past its validity on the business clock (derived by the server).
  final bool expired;
  final List<QuoteRevision> revisions;
  final QuoteDecision? decision;

  /// The one initial invoice this quote became, when it did.
  final String? invoiceId;

  /// #4623 SO2 -- the order made from this quote, when one was.
  final QuoteOrder? order;

  /// The deposit that stands on it: its invoice is neither void nor credited in full.
  final QuoteDeposit? deposit;

  /// When and why the business set it aside; null for every other quote.
  final QuoteSetAside? setAside;

  /// Whether the server can set a quote aside: an older one never names it.
  final bool serverSetsAside;

  /// Whether the page offers to set it aside. What was made from it is no reason to hide that: the refusal says it.
  bool get canBeSetAside => serverSetsAside && status == QuoteStatus.accepted;

  /// Whether the quote is invoiced from its order: it has one that was not cancelled.
  bool get invoicedFromOrder => order != null && !order!.cancelled;

  /// The revision an edit works on: the open draft, else none.
  QuoteRevision? get draft => revisions.where((r) => !r.sent).lastOrNull;

  /// The revision the customer is offered now: the latest sent, not superseded.
  QuoteRevision? get current =>
      revisions.where((r) => r.sent && !r.superseded).lastOrNull;

  /// Whether the issuer can still act on it: a draft or a sent quote.
  bool get openForActions =>
      status == QuoteStatus.draft ||
      status == QuoteStatus.sent ||
      status == QuoteStatus.accepted;

  /// What the list shows: the working draft, else the current sent revision.
  QuoteRevision? get shown => draft ?? current ?? revisions.lastOrNull;
}

/// What the issuer enters for a draft revision.
@immutable
class QuoteDraftInput {
  const QuoteDraftInput({
    required this.subjectId,
    required this.lines,
    this.issuedOn,
    this.validUntil,
    this.buyerReference = '',
    this.purchaseOrder = '',
    this.notes = '',
    this.terms,
    this.header,
    this.requestId,
  });

  final String subjectId;
  final List<StandaloneLine> lines;

  /// The request a new quote is made by: sent again after a lost answer, it makes the quote one time. Null for a save of
  /// a quote that is there.
  final String? requestId;

  /// Null: the business's today, and the end its own default validity gives.
  final DateTime? issuedOn;
  final DateTime? validUntil;
  final String buyerReference;
  final String purchaseOrder;
  final String notes;

  /// #4712 -- the terms the quote names; null while the business keeps no profiles (nothing is sent).
  final DocumentTerms? terms;

  /// The header the save names; null: nothing is sent and the server keeps the stored one.
  final QuoteHeader? header;

  /// What a save sends of the quote itself: everything but the terms, which are written on the quote saved.
  Map<String, Object?> toWire() => {
    'p_subject': subjectId,
    'p_issued_on': issuedOn == null ? null : isoDay(issuedOn!),
    'p_valid_until': validUntil == null ? null : isoDay(validUntil!),
    'p_buyer_reference': buyerReference,
    'p_purchase_order': purchaseOrder,
    'p_notes': notes,
    'p_lines': [for (final l in lines) l.toDatedWire()],
    // named only when the save states a header: the server keeps the stored one otherwise
    if (header case final header?) 'p_header': header.toWire(),
  };

  /// What the quote says, as one comparable text.
  String get content => jsonEncode({...toWire(), 'terms': terms?.profileId});

  /// The same quote, made by the request [id].
  QuoteDraftInput madeBy(String id) => QuoteDraftInput(
    subjectId: subjectId,
    lines: lines,
    issuedOn: issuedOn,
    validUntil: validUntil,
    buyerReference: buyerReference,
    purchaseOrder: purchaseOrder,
    notes: notes,
    terms: terms,
    header: header,
    requestId: id,
  );
}

/// A saved or amended draft: its quote, revision and the version to edit next.
@immutable
class QuoteSaved {
  const QuoteSaved({
    required this.quoteId,
    required this.revision,
    required this.version,
    this.missing = const [],
  });

  factory QuoteSaved.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'customer quote draft');
    return QuoteSaved(
      quoteId: r.string('quote_id'),
      revision: r.integer('revision'),
      version: r.integer('version'),
      missing: r.strings('missing'),
    );
  }

  /// What the saved draft still lacks, by the server's names.
  final List<String> missing;

  final String quoteId;
  final int revision;
  final int version;
}

/// A sent revision: its reference (taken from the quote series at the first send).
@immutable
class QuoteSent {
  const QuoteSent({
    required this.quoteId,
    required this.reference,
    required this.revision,
    required this.replayed,
  });

  factory QuoteSent.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'send_customer_quote_v1');
    return QuoteSent(
      quoteId: r.string('quote_id'),
      reference: r.stringOr('reference'),
      revision: r.integer('revision'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String quoteId;
  final String reference;
  final int revision;
  final bool replayed;
}

/// What the issuer enters when recording the customer's answer: never the
/// customer's signature, the issuer's own record of a decision.
@immutable
class QuoteDecisionInput {
  const QuoteDecisionInput({
    required this.accepted,
    required this.revision,
    required this.decidedOn,
    required this.source,
    this.evidence = '',
  });

  final bool accepted;

  /// The sent, current revision the answer is about.
  final int revision;
  final DateTime decidedOn;

  /// `received_outside_app`, `verbal`, `email` or `other`.
  final String source;
  final String evidence;
}

/// The server's reads and writes of customer quotes.
abstract interface class CustomerQuoteRepository {
  Future<List<CustomerQuote>> quotes(String workspaceId);

  Future<CustomerQuote> quote(String workspaceId, String quoteId);

  /// Creates a quote ([quoteId] null) or edits its working draft at [expectedVersion].
  Future<QuoteSaved> saveDraft(
    String workspaceId, {
    required QuoteDraftInput input,
    String? quoteId,
    int? expectedVersion,
  });

  /// Opens a new working draft revision of a sent quote.
  Future<QuoteSaved> amend(String workspaceId, String quoteId);

  /// Freezes [revision] at [version]; the first send takes the reference.
  Future<QuoteSent> send(
    String workspaceId,
    String quoteId, {
    required int revision,
    required int version,
  });

  /// Records the customer's answer to the current sent revision.
  Future<void> recordDecision(
    String workspaceId,
    String quoteId,
    QuoteDecisionInput decision,
  );

  /// Previews the invoice of an accepted quote for the stated dates; nothing is issued.
  Future<QuoteConversionPrep> prepareConversion(
    String workspaceId,
    String quoteId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  });

  /// Issues the one initial invoice of an accepted quote under [requestId]; the
  /// same quote answers the same invoice whatever the request.
  Future<QuoteConverted> convert(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  });

  Future<void> cancel(String workspaceId, String quoteId);

  /// Sets an accepted quote aside for [reason]. [dropDrafts] deletes its unfinished invoice with it, which the person was
  /// asked for. The same request again changes nothing.
  Future<void> setAside(String workspaceId, String quoteId, {required String reason, required bool dropDrafts});

  /// Discards a working draft that was never sent.
  Future<void> discardDraft(String workspaceId, String quoteId);
}
