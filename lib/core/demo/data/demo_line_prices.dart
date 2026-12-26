// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The configured prices of the Demo's quote and order lines, by the server's rules: on an order with a discount, the
// list price less that discount; else the customer's negotiated price, else the lower of the promotion (or the list
// price) and the list price less the negotiated percentage; a price typed by hand is kept, and one the customer accepted
// is not worked out again. The reader answers the editors as the server's RPC does; the two repositories price their
// saves and check their confirmations through the functions here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../format/amount_input.dart' show amountInputText;
import 'quotes/demo_quotes_domain.dart';

/// The catalogue's prices of an item or a service per inventory unit: the list price, and the promotion running today.
typedef DemoCataloguePrice = ({int listCents, int? promoCents});

/// What a customer's deal says of an item: from when, the percentage off the list price, and the item's own price.
typedef DemoDealPrice = ({DateTime validFrom, double? percent, int? itemCents});

/// How an item is sold: its variant's own price, and what a price per inventory unit makes of the unit sold (`own`: a
/// price the unit carries itself stands first), null when the item does not convert to it.
typedef DemoSoldAs = ({int? ownCents, int? Function(int cents, {required bool own}) inUnit});

/// What the Demo's prices are read from, each at the moment a price is asked for.
abstract interface class DemoPriceSources {
  /// The business's currency.
  String get currency;

  /// The business's today, the day of a document that names none.
  DateTime get today;

  /// Whether the space has price negotiations on.
  bool get negotiationsOn;

  /// Whether the space has promotions on.
  bool get promotionsOn;

  /// The prices of the item or service [itemId], a retired one too; null for one the space does not know.
  DemoCataloguePrice? catalogue(String itemId);

  /// What the deal in force of the customer [memberId] says of [itemId]; null when there is none.
  DemoDealPrice? dealOf(String memberId, String itemId);

  /// How [itemId], or its variant [variantId], is sold in [unit]; null for a variant the item does not have.
  Future<DemoSoldAs?> soldAs(String workspaceId, String itemId, {required String unit, String? variantId});
}

/// What the Demo knows of the variants an item is sold in, beside the prices of its lines.
abstract interface class DemoVariantChoices {
  /// The own price of each variant of [itemId] still sold, null for one at the item's price; empty for an item with none.
  Future<List<int?>> variantPrices(String workspaceId, String itemId);
}

/// The prices of the variants [line] may still choose from, as [prices] knows them; empty once one is chosen, for a line
/// of no item, and where nothing is known of variants.
Future<List<int?>> _openVariants(LinePriceReader? prices, String workspaceId, StandaloneLine line) async =>
    switch ((prices, line.itemId)) {
      (final DemoVariantChoices choices, final item?) when line.isGoods && line.variantId == null =>
        await choices.variantPrices(workspaceId, item),
      _ => const [],
    };

/// The identities of those of [lines] whose item has variants and none is chosen: a draft may wait with them, and they
/// are named as missing.
Future<Set<String>> demoVariantsOpen(LinePriceReader? prices, String workspaceId, List<StandaloneLine> lines) async => {
  for (final line in lines)
    if ((await _openVariants(prices, workspaceId, line)).isNotEmpty) ?line.lineId,
};

/// Answers the configured price of a line as `order_line_price_v1` does.
class DemoLinePrices implements LinePriceReader {
  const DemoLinePrices(this._sources);

  final DemoPriceSources _sources;

  static const _nothing = ConfiguredLinePrice(price: LinePrice.none);

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async {
    final currency = _sources.currency;
    if ((question.currency ?? currency) != currency) return _nothing;
    final item = _sources.catalogue(question.itemId);
    final sold = item == null
        ? null
        : await _sources.soldAs(workspaceId, question.itemId, unit: question.unit, variantId: question.variantId);
    if (item == null || sold == null) return _nothing;
    final own = sold.ownCents;
    final list = sold.inUnit(own ?? item.listCents, own: own == null);
    // a variant with its own price takes no promotion of its item
    final promo = own == null && _sources.promotionsOn ? item.promoCents : null;
    final today = promo == null ? list : sold.inUnit(promo, own: true);
    if (list == null || today == null) return _nothing;
    final deal = _dealFor(question);
    // a deal's price is of one inventory unit: a unit's own price does not stand before it
    final agreed = switch (deal?.itemCents) {
      final cents? => sold.inUnit(cents, own: false),
      null => null,
    };
    final chosen = _chosen(list, today, percent: deal?.percent, agreed: agreed, since: deal?.validFrom);
    return switch (question.orderDiscount) {
      final percent? => _discounted(chosen, list, percent),
      null => chosen,
    };
  }

  /// The price under the discount on the order: [list] less [percent], a half cent rounded up as on the server, with
  /// what the customer's deal would have given when [chosen] is the deal's price.
  ConfiguredLinePrice _discounted(ConfiguredLinePrice chosen, int list, String percent) {
    // in hundredths of a percent, so nothing is lost to a binary fraction
    final off = (num.parse(percent) * 100).round();
    return ConfiguredLinePrice(
      unitPrice: _decimal((list * (10000 - off) + 5000) ~/ 10000),
      price: LinePrice(
        LinePriceSource.orderDiscount,
        listUnitPrice: chosen.price.listUnitPrice,
        discountPercent: percent,
        negotiatedUnitPrice: switch (chosen.price.source) {
          LinePriceSource.negotiatedPrice || LinePriceSource.negotiatedDiscount => chosen.unitPrice,
          _ => null,
        },
      ),
    );
  }

  /// What the customer's deal says of the item, when it is in force on the document's date.
  DemoDealPrice? _dealFor(LinePriceQuestion question) {
    final member = question.memberId;
    if (member == null || !_sources.negotiationsOn) return null;
    final deal = _sources.dealOf(member, question.itemId);
    return deal == null || deal.validFrom.isAfter(question.onDate ?? _sources.today) ? null : deal;
  }

  /// The price the server chooses among the [agreed] one, [today]'s and [list] less [percent], with where it comes
  /// from and, when the deal gave it, the deal's first day [since].
  ConfiguredLinePrice _chosen(
    int list,
    int today, {
    required double? percent,
    required int? agreed,
    required DateTime? since,
  }) {
    final less = percent == null ? null : (list * (100 - percent) / 100).round();
    final (cents, source) = switch ((agreed, less)) {
      (final agreed?, _) => (agreed, LinePriceSource.negotiatedPrice),
      (_, final less?) when less < today => (less, LinePriceSource.negotiatedDiscount),
      _ => (today, today == list ? LinePriceSource.list : LinePriceSource.promo),
    };
    return ConfiguredLinePrice(
      unitPrice: _decimal(cents),
      price: LinePrice(
        source,
        listUnitPrice: _decimal(list),
        discountPercent: source == LinePriceSource.negotiatedDiscount ? _trimmed('$percent') : null,
        agreedFrom: switch (source) {
          LinePriceSource.negotiatedPrice || LinePriceSource.negotiatedDiscount => since,
          _ => null,
        },
      ),
    );
  }

  /// [cents] in the business's currency, as the server writes an amount.
  String _decimal(int cents) => demoAmountText(cents, currency: _sources.currency);
}

/// [cents] of [currency] as the server writes an amount: decimal text without trailing zeros.
String demoAmountText(int cents, {required String currency}) =>
    _trimmed(amountInputText(cents, currency: currency, locale: 'en'));

/// [text], decimal text, without its trailing zeros.
String _trimmed(String text) => text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;

/// The document a line is priced for: its customer, its date, its currency (null: the business's), the line of a quote or
/// of an order returned the customer accepted for one of its lines, when there is one, and the lines of its own revision
/// in force, which an amendment keeps the prices of. On an order also its discount in percent (null: none) and the one its
/// draft had before the save: while they are the same, accepted prices are kept.
typedef DemoPricedDocument = ({
  String workspaceId,
  String memberId,
  DateTime on,
  String? currency,
  StandaloneLine? Function(StandaloneLine line) acceptedOf,
  List<StandaloneLine> inForce,
  String? discount,
  String? discountWas,
});

/// The catalogue item or service of [line]; null for a line of neither.
String? _soldBy(StandaloneLine line) => line.itemId ?? line.serviceId;

/// What of a line its price was given for, the price included: two lines with the same facts were priced alike.
Object _facts(StandaloneLine l) => (
  l.itemId,
  l.variantId,
  l.serviceId,
  l.unitCode,
  _number(l.unitPrice),
  l.grossPrice,
  _number(l.baseQuantity),
);

/// [text] as its number, so "45" and "45.00" are the same price as on the server; the text itself when it is none.
Object _number(String text) => num.tryParse(text) ?? text;

/// The price of the line [line] repeats as the customer accepted it, when nothing of it changed since. A line that is
/// not [stored] in the draft is new, and repeats none of the revision in force. [percent] is the percentage the draft's
/// line was priced with, when it says one: two percentages may round to one price.
LinePrice? _agreed(
  StandaloneLine line,
  LinePriceSource source,
  DemoPricedDocument document, {
  bool stored = true,
  String? percent,
}) {
  final repeated = [
    ?document.acceptedOf(line),
    if (stored) ...document.inForce.where((l) => l.lineId == line.lineId),
  ];
  for (final accepted in repeated) {
    if (accepted.price?.source == source &&
        (percent == null || accepted.price?.discountPercent == percent) &&
        _facts(accepted) == _facts(line)) {
      return accepted.price;
    }
  }
  return null;
}

/// The identities of the draft's [lines] whose price the customer accepted, as the server's `accepted_lines`.
List<String> demoAcceptedLines(List<StandaloneLine> lines, DemoPricedDocument document) => [
  for (final line in lines)
    if (line.price case final price? when price.source != LinePriceSource.manual && _soldBy(line) != null)
      if (_agreed(line, price.source, document, percent: price.discountPercent) != null) ?line.lineId,
];

/// The price configured now for [line] of [document].
Future<ConfiguredLinePrice> _configured(
  LinePriceReader? prices,
  StandaloneLine line,
  DemoPricedDocument document,
) async =>
    // a repository of a widget test has no catalogue: nothing is configured there
    await prices?.linePrice(
      document.workspaceId,
      LinePriceQuestion(
        itemId: _soldBy(line)!,
        unit: line.unitCode,
        memberId: document.memberId,
        variantId: line.variantId,
        quantity: line.quantity,
        onDate: document.on,
        currency: document.currency,
        orderDiscount: document.discount,
      ),
    ) ??
    const ConfiguredLinePrice(price: LinePrice.none);

/// The lines [sent] by a save, each with its price and where it comes from, as the server stores them; [stored] are the
/// draft's lines before. A line that does not say where its price comes from keeps what was stored for it while nothing
/// its price was given for changed, else its price counts as typed. An accepted price is kept only while the draft still
/// stores it: once a save replaced it, sending it again does not bring it back. A discount on the order set, changed or
/// cleared by the save prices every line but a typed one again.
Future<List<StandaloneLine>> demoLinesPriced(
  LinePriceReader? prices, {
  required List<StandaloneLine> sent,
  required List<StandaloneLine> stored,
  required DemoPricedDocument document,
}) async {
  final before = {for (final s in stored) ?s.lineId: s};
  final out = <StandaloneLine>[];
  for (final line in sent) {
    final had = before[line.lineId];
    final same = had != null && _facts(had) == _facts(line);
    final kept = same ? had.price : null;
    final source = (line.price ?? kept ?? LinePrice.manual).source;
    final accepted = document.discount == document.discountWas && (had == null || kept?.source == source)
        ? _agreed(line, source, document, stored: had != null, percent: kept?.discountPercent)
        : null;
    if (_soldBy(line) == null) {
      out.add(line.withPrice(LinePrice.none));
    } else if (source == LinePriceSource.manual) {
      out.add(line.withPrice(LinePrice.manual));
    } else if (line.isGoods &&
        (line.unitCode.isEmpty ||
            (await _openVariants(prices, document.workspaceId, line)).any((cents) => cents != null))) {
      // the unit or the variant decides the price: while it is open there is none, and one nobody typed is not kept
      out.add(line.copyWith(unitPrice: '').withPrice(LinePrice.none));
    } else if (accepted != null) {
      out.add(line.withPrice(accepted));
    } else {
      final now = await _configured(prices, line, document);
      out.add(switch (now.unitPrice) {
        final price? => line.copyWith(unitPrice: price, grossPrice: now.gross).withPrice(now.price),
        null => line.withPrice(LinePrice.none),
      });
    }
  }
  return out;
}

/// The facts the server refuses a confirmation or a sending with (DKQ13): each of [lines] whose configured price is no
/// longer the one saved. Typed and accepted prices are not judged.
Future<List<String>> demoPricesMoved(
  LinePriceReader? prices,
  List<StandaloneLine> lines, {
  required DemoPricedDocument document,
}) async {
  final moved = <String>[];
  for (final (i, line) in lines.indexed) {
    final source = (line.price ?? LinePrice.manual).source;
    if (_soldBy(line) == null ||
        source == LinePriceSource.manual ||
        _agreed(line, source, document, percent: line.price?.discountPercent) != null) {
      continue;
    }
    final now = await _configured(prices, line, document);
    final differs = switch (now.unitPrice) {
      final price? => num.parse(price) != num.tryParse(line.unitPrice) || now.gross != line.grossPrice,
      null => source != LinePriceSource.none,
    };
    if (differs) moved.add(LinePriceChange(line: i + 1, saved: line.unitPrice, now: now.unitPrice).fact);
  }
  return moved;
}

/// Where the price of each of [lines] comes from in the shape of the server's `line_prices`: a line saved before the
/// sources were kept has a typed price when it names an item, else none.
Map<String, Map<String, Object?>> demoLinePricesJson(List<StandaloneLine> lines) => {
  for (final l in lines) ?l.lineId: _priceJson(l.price ?? (_soldBy(l) == null ? LinePrice.none : LinePrice.manual)),
};

Map<String, Object?> _priceJson(LinePrice p) => {
  'source': p.source.wire,
  'list_unit_price': ?p.listUnitPrice,
  'discount_percent': ?p.discountPercent,
  'agreed_from': ?switch (p.agreedFrom) {
    final day? => isoDay(day),
    null => null,
  },
  'negotiated_unit_price': ?p.negotiatedUnitPrice,
};
