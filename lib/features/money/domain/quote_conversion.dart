// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the conversion of an accepted quote into its one initial
// invoice, as the server answers it: the real issuer's preview of the invoice
// set against what was accepted, and the invoice it became. Split from
// customer_quote.dart (#4623 SO2), which exports it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'quote_deposit.dart';

/// What the invoice of an accepted quote would be, as the real issuer previews
/// it: the facts it cannot accept, or its amounts, set against what was accepted.
@immutable
class QuoteConversionPrep {
  const QuoteConversionPrep({
    required this.draftRevision,
    required this.missing,
    required this.acceptedTotalCents,
    required this.wouldBeTotalCents,
    required this.currency,
    required this.contextChanged,
    required this.reviewDigest,
    this.lines = const [],
    this.vatTotals = const [],
    this.deducted = const [],
    this.deposit,
    this.depositRateChanged = false,
  });

  factory QuoteConversionPrep.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'prepare_quote_conversion_v1');
    final outer = r.objectOrNull('preview');
    final inner = outer?.objectOrNull('preview');
    return QuoteConversionPrep(
      draftRevision: r.integer('draft_revision'),
      missing: outer?.strings('missing') ?? const [],
      acceptedTotalCents: _minor(
        r.string('accepted_total_cents'),
        'accepted_total_cents',
      ),
      wouldBeTotalCents: inner?.intOrNull('total_cents'),
      currency: inner?.stringOr('currency') ?? '',
      contextChanged: r.isTrue('context_changed'),
      reviewDigest: r.stringOr('review_digest'),
      lines: _linesOf(inner),
      vatTotals: vatTotalsOfPreview(inner),
      deducted: _linesOf(inner, only: _takesDepositOff),
      deposit: QuoteDeposit.maybeFromJson(r.objectOrNull('deposit')),
      depositRateChanged: r.isTrue('deposit_rate_changed'),
    );
  }

  /// Reads `prepare_quote_deposit_v1`: the amount that was asked stands where a conversion has the accepted total.
  factory QuoteConversionPrep.fromDepositJson(Object? json) {
    final r = JsonReader.of(json, context: 'prepare_quote_deposit_v1');
    final outer = r.objectOrNull('preview');
    final inner = outer?.objectOrNull('preview');
    return QuoteConversionPrep(
      draftRevision: r.integer('draft_revision'),
      missing: outer?.strings('missing') ?? const [],
      acceptedTotalCents: r.integer('amount_minor'),
      wouldBeTotalCents: inner?.intOrNull('total_cents'),
      currency: inner?.stringOr('currency') ?? '',
      contextChanged: r.isTrue('context_changed'),
      reviewDigest: r.stringOr('review_digest'),
      lines: _linesOf(inner),
      vatTotals: vatTotalsOfPreview(inner),
    );
  }

  /// The invoice draft's revision the conversion names.
  final int draftRevision;

  /// The facts the issuer cannot accept yet (`due_on`, `buyer_vat_id`...).
  final List<String> missing;
  final int acceptedTotalCents;

  /// What an issue would come to now; null while the preview has no total (a draft the issuer cannot accept yet).
  final int? wouldBeTotalCents;
  final String currency;

  /// The invoice would differ from what was accepted: it needs an explicit review.
  final bool contextChanged;

  /// The digest of exactly this preview: what a review is confirmed against.
  final String reviewDigest;

  /// Every line of the invoice as the issuer previews it, the ones that take a deposit off included.
  final List<InvoiceLine> lines;

  /// What the invoice comes to per VAT rate, as the issuer previews it.
  final List<InvoiceVatTotal> vatTotals;

  /// Of [lines], the ones below zero that take the paid deposit off.
  final List<InvoiceLine> deducted;

  /// The deposit that stands on the quote; null without one.
  final QuoteDeposit? deposit;

  /// Whether the deposit takes off more than there is because the VAT rate of the sale changed after its invoice; false too
  /// from a server that does not say it.
  final bool depositRateChanged;

  bool get issuable => missing.isEmpty;

  /// What an issue would come to now differs from what was accepted less the deposit it takes off.
  bool get totalMoved =>
      wouldBeTotalCents != null && wouldBeTotalCents != acceptedTotalCents + deducted.fold(0, (sum, l) => sum + l.amountCents);
}

/// The one initial invoice a quote became.
@immutable
class QuoteConverted {
  const QuoteConverted({
    required this.invoiceId,
    required this.number,
    required this.replayed,
  });

  /// Reads the answer of the issuing command [context] names.
  factory QuoteConverted.fromJson(Object? json, {String context = 'convert_customer_quote_v1'}) {
    final r = JsonReader.of(json, context: context);
    return QuoteConverted(
      invoiceId: r.string('invoice_id'),
      number: r.stringOrNull('number'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String invoiceId;

  /// The invoice's number as the server answered, or null when the answer was lost and the invoice was found by its quote.
  final String? number;

  /// True when the quote had already been converted: the answer is that invoice.
  final bool replayed;
}

/// The totals per VAT rate in [preview], as the issuer answered them; none while the preview has none.
List<InvoiceVatTotal> vatTotalsOfPreview(JsonReader? preview) =>
    preview?.objects(
      'vat_totals',
      (v) => InvoiceVatTotal(
        percent: v.number('percent'),
        category: v.stringOr('category'),
        grossCents: v.integer('gross_cents'),
        netCents: v.integer('net_cents'),
        vatCents: v.integer('vat_cents'),
      ),
    ) ??
    const [];

/// The previewed lines in [preview], all or the ones [only] accepts; none while the preview has none.
List<InvoiceLine> _linesOf(JsonReader? preview, {bool Function(JsonReader row)? only}) => [
  for (final (row, line) in preview?.objects('lines', (row) => (row, invoiceLineFromSnapshot(row.json))) ?? const <(JsonReader, InvoiceLine)>[])
    if (only == null || only(row)) line,
];

/// Whether the previewed line [row] takes a deposit off.
bool _takesDepositOff(JsonReader row) =>
    row.objectOrNull('commercial')?.objectOrNull('deposit')?.stringOrNull('role') == 'deducted';

/// A minor-unit amount the server sent as text: an unreadable one is a decoding error, never a zero.
int _minor(String text, String field) =>
    int.tryParse(text) ??
    (throw FormatException(
      'prepare_quote_conversion_v1: $field is not an amount: $text',
    ));
