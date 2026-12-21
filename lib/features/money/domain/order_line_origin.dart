// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The quote line an order line came from, as the server reads it (`line_origins` of each revision of
// `customer_order_json`, migration 1256). The link is by the line's identity, never by its number: the order's lines
// are renumbered and reordered freely and each still names its quote and the quote's own line number. The server
// writes it when an order is made from a quote and keeps it on every save; nothing here decides or changes it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// Where one order line came from: the quote, the revision of it that was accepted and the quote line.
@immutable
class OrderLineOrigin {
  const OrderLineOrigin({
    required this.quoteId,
    required this.revision,
    required this.quoteLineId,
    this.quoteReference,
    this.quoteLineNo,
    this.inferred = false,
  });

  /// Reads one entry of `line_origins`; null for a kind this app does not know, which it then shows nothing for.
  static OrderLineOrigin? fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'order line origin');
    if (r.stringOr('kind') != 'quote') return null;
    return OrderLineOrigin(
      quoteId: r.string('id'),
      revision: r.integer('revision'),
      quoteLineId: r.string('line_id'),
      quoteReference: r.stringOrNull('quote_reference'),
      quoteLineNo: r.stringOrNull('quote_line_no'),
      inferred: r.isTrue('inferred'),
    );
  }

  final String quoteId;

  /// The quote's revision the order was made from: the accepted one.
  final int revision;
  final String quoteLineId;

  /// The quote's number; null only for a quote without one (a server before numbers at creation).
  final String? quoteReference;

  /// The quote line's own number in that revision, whatever the order line's number is now.
  final String? quoteLineNo;

  /// True when the order was made before its lines named their origin: the server matched the line by its identity
  /// in the accepted revision of the order's quote.
  final bool inferred;
}

/// The origins of a revision's lines by line identity, as `line_origins` gives them; empty from a server before them.
Map<String, OrderLineOrigin> lineOriginsOf(JsonReader r) =>
    switch (r.raw('line_origins')) {
      final Map<String, Object?> m => {
        // an entry of a kind this app does not know is left out
        for (final e in m.entries) e.key: ?OrderLineOrigin.fromJson(e.value),
      },
      _ => const {},
    };
