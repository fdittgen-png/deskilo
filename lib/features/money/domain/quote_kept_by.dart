// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was made from an accepted quote and keeps it from being set aside, as the server names it.

/// What stands in the way of setting a quote aside, by the server's own word ([wire]).
enum QuoteKeptBy {
  order('order', 'order_id'),
  invoice('invoice', 'invoice_id'),
  deposit('deposit', 'invoice_id'),
  delivery('delivery', 'delivery_id'),
  service('service', 'fulfilment_id'),
  partnerOrder('partner_order'),

  /// An invoice that was begun and not issued: it can be deleted together with the quote.
  draft('draft');

  const QuoteKeptBy(this.wire, [this.idKey]);

  /// The word of the server's refusal.
  final String wire;

  /// Under which name the refusal carries the document; null where it names none.
  final String? idKey;

  /// The reason the server calls [wire]; null when it names nothing this app knows.
  static QuoteKeptBy? of(String? wire) => values.where((v) => v.wire == wire).firstOrNull;
}
