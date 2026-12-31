// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was made from an accepted quote and keeps it from being set aside, as the server names it.
import 'dart:convert';

/// What stands in the way of setting a quote aside, by the server's own word ([wire]).
enum QuoteKeptBy {
  order('order'),
  invoice('invoice'),
  deposit('deposit'),
  delivery('delivery'),
  service('service'),
  partnerOrder('partner_order'),

  /// An invoice that was begun and not issued: it can be deleted together with the quote.
  draft('draft');

  const QuoteKeptBy(this.wire);

  /// The word of the server's refusal.
  final String wire;

  /// Reads the detail of the refusal; null when it names nothing this app knows.
  static QuoteKeptBy? read(String detail) {
    final Object? said;
    try {
      said = jsonDecode(detail);
    } on FormatException {
      return null;
    }
    final reason = said is Map ? said['reason'] : null;
    return values.where((v) => v.wire == reason).firstOrNull;
  }
}
