// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the unit price of a quotation or an order line comes from, as the server answers it (migration 1266): the
// customer's negotiated price or percentage, the discount on the order, a promotion, the list price, a price typed by
// hand, or nothing at all.
// The server chooses the price, here only its answer is read: an amount is never worked out in the app.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// The source of a line's price, by the word the server stores.
enum LinePriceSource {
  /// The price agreed with the customer for this item.
  negotiatedPrice('negotiated_price'),

  /// The list price less the percentage agreed with the customer.
  negotiatedDiscount('negotiated_discount'),

  /// The list price less the discount on the order, which stands in place of what was agreed with the customer.
  orderDiscount('order_discount'),

  /// The item's promotion.
  promo('promo'),

  /// The item's list price.
  list('list'),

  /// Typed by hand: the server never replaces it.
  manual('manual'),

  /// Nothing is configured for the line, or it names neither an item nor a service.
  none('none');

  const LinePriceSource(this.wire);

  /// The word on the wire.
  final String wire;

  /// The source [word] names; null for a word this app does not know, which it then shows nothing for.
  static LinePriceSource? of(String? word) {
    for (final s in values) {
      if (s.wire == word) return s;
    }
    return null;
  }

  /// Whether the price is the business's configuration, so the server may work it out again.
  bool get configured => this != manual && this != none;
}

/// Where one line's price comes from, with what it was reduced from.
@immutable
class LinePrice {
  const LinePrice(this.source, {this.listUnitPrice, this.discountPercent, this.agreedFrom, this.negotiatedUnitPrice});

  /// A price typed by hand.
  static const manual = LinePrice(LinePriceSource.manual);

  /// No configured price.
  static const none = LinePrice(LinePriceSource.none);

  /// Reads the price keys the server gives beside a line; null for a source this app does not know.
  static LinePrice? fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'line price');
    final source = LinePriceSource.of(r.stringOrNull('source'));
    return source == null
        ? null
        : LinePrice(
            source,
            listUnitPrice: r.stringOrNull('list_unit_price'),
            discountPercent: r.stringOrNull('discount_percent'),
            agreedFrom: DateTime.tryParse(r.stringOrNull('agreed_from') ?? ''),
            negotiatedUnitPrice: r.stringOrNull('negotiated_unit_price'),
          );
  }

  final LinePriceSource source;

  /// The list price of the line's unit, as decimal text; null for a typed price or none.
  final String? listUnitPrice;

  /// The percentage taken off the list price, as decimal text; null unless a percentage gave the price.
  final String? discountPercent;

  /// The first day of the customer's agreement that gave the price; null when no agreement did.
  final DateTime? agreedFrom;

  /// The price the customer's agreement would have given, which the discount on the order replaced, as decimal text;
  /// null when there is no such discount or nothing was agreed.
  final String? negotiatedUnitPrice;

  /// The list price when [unitPrice] is not it, so a reader is told what the price was reduced (or raised) from.
  String? listBeside(String unitPrice) => switch (listUnitPrice) {
    final list? when num.tryParse(list) != num.tryParse(unitPrice) => list,
    _ => null,
  };

  /// The percentage taken off the list price, as a number; null when there is none.
  num? get percent => num.tryParse(discountPercent ?? '');

  /// The list price when [unitPrice] is below it: what a customer's document says the price was reduced from.
  String? reducedFrom(String unitPrice) {
    final list = num.tryParse(listUnitPrice ?? '');
    final price = num.tryParse(unitPrice);
    return list != null && price != null && price < list ? listUnitPrice : null;
  }
}

/// Whether the decimal texts [a] and [b] are the same price ("45" and "45.00" are).
bool samePrice(String a, String b) => num.tryParse(a) == num.tryParse(b);

/// The price source of each line of a revision by the line's identity, as `line_prices` gives them; empty from a server
/// before them.
Map<String, LinePrice> linePricesOf(JsonReader r) => switch (r.raw('line_prices')) {
  final Map<String, Object?> m => {
    for (final e in m.entries) e.key: ?LinePrice.fromJson(e.value),
  },
  _ => const {},
};

/// The lines of a draft whose price the customer accepted, by identity, as `accepted_lines` names them; empty from a
/// server before them, and for a revision that is no draft.
Set<String> acceptedLinesOf(JsonReader r) => switch (r.raw('accepted_lines')) {
  final List<Object?> ids => {for (final id in ids) if (id is String) id},
  _ => const {},
};

/// What the configured price of a line depends on: who buys, what, in which unit, when, in which currency and
/// at which discount on the order.
@immutable
class LinePriceQuestion {
  const LinePriceQuestion({
    required this.itemId,
    required this.unit,
    this.memberId,
    this.variantId,
    this.quantity,
    this.onDate,
    this.currency,
    this.orderDiscount,
  });

  /// The item or the service of the line.
  final String itemId;
  final String unit;

  /// The customer; null before one is chosen, and for a customer met once who is not kept yet.
  final String? memberId;
  final String? variantId;

  /// The quantity as decimal text; the server configures no price by quantity.
  final String? quantity;

  /// The document's date; null: the business's today.
  final DateTime? onDate;

  /// The document's currency; null: the business's.
  final String? currency;

  /// The discount on the order in percent, as decimal text; null when it has none, as every quotation.
  final String? orderDiscount;
}

/// The configured price of a line, as the server answers it.
@immutable
class ConfiguredLinePrice {
  const ConfiguredLinePrice({required this.price, this.unitPrice, this.gross = true});

  factory ConfiguredLinePrice.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'order_line_price_v1');
    final found = r.isTrue('found');
    return ConfiguredLinePrice(
      price: found ? LinePrice.fromJson(json) ?? LinePrice.none : LinePrice.none,
      unitPrice: found ? r.string('unit_price') : null,
      gross: r.stringOrNull('basis') != 'net',
    );
  }

  final LinePrice price;

  /// The unit price as decimal text; null when none is configured.
  final String? unitPrice;

  /// Whether [unitPrice] includes the tax.
  final bool gross;
}

/// Reads the configured price of a line before it is saved.
abstract interface class LinePriceReader {
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question);
}

/// One line whose configured price moved between the save and the confirmation or the sending.
@immutable
class LinePriceChange {
  const LinePriceChange({required this.line, required this.saved, required this.now});

  /// Reads one fact of the refusal (`line_<n>_unit_price:<saved>:<now>`); null for any other fact.
  static LinePriceChange? parse(String fact) {
    final m = _shape.firstMatch(fact);
    return m == null ? null : LinePriceChange(line: int.parse(m[1]!), saved: m[2]!, now: m[3]!.isEmpty ? null : m[3]);
  }

  static final _shape = RegExp(r'^line_(\d+)_unit_price:([^:]*):([^:]*)$');

  /// The refusal's fact for this change, as the server writes it.
  String get fact => 'line_${line}_unit_price:$saved:${now ?? ''}';

  /// The position of the line in the document, from 1.
  final int line;

  /// The saved unit price, as decimal text.
  final String saved;

  /// The price configured now, as decimal text; null when none is any more.
  final String? now;
}
