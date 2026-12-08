// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the conversion of an accepted quote into its one initial
// invoice, as the server answers it: the real issuer's preview of the invoice
// set against what was accepted, and the invoice it became. Split from
// customer_quote.dart (#4623 SO2), which exports it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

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

  bool get issuable => missing.isEmpty;

  /// What an issue would come to now differs from what was accepted.
  bool get totalMoved =>
      wouldBeTotalCents != null && wouldBeTotalCents != acceptedTotalCents;
}

/// The one initial invoice a quote became.
@immutable
class QuoteConverted {
  const QuoteConverted({
    required this.invoiceId,
    required this.number,
    required this.replayed,
  });

  factory QuoteConverted.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'convert_customer_quote_v1');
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

/// A minor-unit amount the server sent as text: an unreadable one is a decoding error, never a zero.
int _minor(String text, String field) =>
    int.tryParse(text) ??
    (throw FormatException(
      'prepare_quote_conversion_v1: $field is not an amount: $text',
    ));
