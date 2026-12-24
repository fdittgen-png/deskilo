// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server answers when an order is saved, confirmed or made from a quote: the ids, the version to edit next
// and, for a save, the currency the draft is in. Kept apart from the order itself, which reads a whole order.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'customer_order_header.dart';

/// A saved or amended draft: its order, revision, the version to edit next and the currency the server kept.
@immutable
class OrderSaved {
  const OrderSaved({required this.orderId, required this.revision, required this.version, this.currency, this.missing = const []});

  /// Reads the answer of a save or an amendment; an older server names no currency.
  factory OrderSaved.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'customer order draft');
    return OrderSaved(
      orderId: r.string('order_id'),
      revision: r.integer('revision'),
      version: r.integer('version'),
      currency: r.stringOrNull(CustomerOrderHeader.currencyKey),
      missing: r.strings('missing'),
    );
  }

  /// What the saved draft still lacks, by the server's names.
  final List<String> missing;

  final String orderId;
  final int revision;
  final int version;

  /// The currency the draft is in after the save, by its code: a draft never confirmed takes the business's, whatever
  /// was sent. Null: the server did not say.
  final String? currency;
}

/// A confirmed revision: its reference (taken from the order series at the first confirmation).
@immutable
class OrderConfirmed {
  const OrderConfirmed({
    required this.orderId,
    required this.reference,
    required this.revision,
    required this.replayed,
  });

  factory OrderConfirmed.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'confirm_customer_order_v1');
    return OrderConfirmed(
      orderId: r.string('order_id'),
      reference: r.stringOr('reference'),
      revision: r.integer('revision'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String orderId;
  final String reference;
  final int revision;
  final bool replayed;
}

/// #4623 SO2 -- the order of an accepted quote: made now, or the one it already has ([replayed]).
@immutable
class OrderFromQuote {
  const OrderFromQuote({required this.orderId, required this.replayed});

  factory OrderFromQuote.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'create_order_from_quote_v1');
    return OrderFromQuote(orderId: r.string('order_id'), replayed: r.isTrue('replayed'));
  }

  final String orderId;
  final bool replayed;
}
