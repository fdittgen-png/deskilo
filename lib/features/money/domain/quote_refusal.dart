// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server refuses of a customer quote, by its own codes. Split from customer_quote.dart, which exports it.
import '../../../core/failure/app_failure.dart';
import 'quote_kept_by.dart';

export 'quote_kept_by.dart';

/// What the server refused, by its own code (DKQ01-DKQ10, DKN01, DKI01...).
enum QuoteRefusalKind {
  /// DKQ26: something made from an accepted quote still stands; the detail names it.
  kept,

  /// DKQ02: the draft changed since it was read.
  stale,

  /// DKQ03: the quote is in a state that does not allow this.
  state,

  /// DKQ04: the offer is past its validity, so an acceptance is refused.
  expired,

  /// DKQ08: the invoice would differ from what was accepted; the reviewed
  /// digest of exactly what would be issued is needed ([QuoteRefusal.detail]).
  needsReview,

  /// DKQ06 (or DKI01): the quote is not complete; [QuoteRefusal.missing] names what.
  incomplete,

  /// DKQ13: a configured price moved since the draft was saved; [QuoteRefusal.missing] says which ([LinePriceChange]).
  pricesChanged,

  /// DKQ10: quotes are switched off in this business.
  featureOff,

  /// DKN01 / DKQ07: not allowed (right, or an assistant session).
  notAllowed,

  /// Anything else the server said no to.
  other,
}

class QuoteRefusal implements TypedRefusal {
  const QuoteRefusal(this.kind, {this.missing = const [], this.detail = '', this.kept, this.keptId});

  final QuoteRefusalKind kind;

  /// What the server attached: for [QuoteRefusalKind.needsReview] the digest of
  /// the invoice that would be issued now.
  final String detail;

  /// What keeps the quote from being set aside, for [QuoteRefusalKind.kept]; null when this app does not know it.
  final QuoteKeptBy? kept;

  /// The order, invoice, delivery or service [kept] speaks of; null where there is no page to open.
  final String? keptId;

  /// The facts the server named (`valid_until`, `line_1_quantity`...), if any.
  final List<String> missing;

  @override
  String toString() => 'QuoteRefusal($kind, $missing)';
}
