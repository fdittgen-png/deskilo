// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The configured prices of the Demo's quote and order lines, by the server's rules (1262): the customer's negotiated
// price, else the lower of the promotion (or the list price) and the list price less the negotiated percentage; a price
// typed by hand is kept, and one the customer accepted is not worked out again. The reader answers the editors as the
// server's RPC does; the two repositories price their saves and check their confirmations through the functions here.
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_config_commands.dart';
import 'package:deskilo/features/stock/domain/unit_conversions.dart';

import '../../format/amount_input.dart' show amountInputText;

/// What the Demo's prices are read from, each at the moment a price is asked for.
abstract interface class DemoPriceSources {
  /// The business's currency.
  String get currency;

  /// The business's today, which decides a promotion.
  DateTime get today;
  bool get negotiationsOn;
  bool get promotionsOn;

  /// The catalogue with the retired items.
  List<ServiceItem> get services;

  /// The deal in force of the customer [memberId]; null when there is none.
  NegotiationDeal? dealOf(String memberId);
  StockConfigCommands get stock;
  Future<List<UnitConversion>> conversions(String workspaceId);
}

/// Answers the configured price of a line as `order_line_price_v1` does.
class DemoLinePrices implements LinePriceReader {
  const DemoLinePrices(this._sources);

  final DemoPriceSources _sources;

  static const _nothing = ConfiguredLinePrice(price: LinePrice.none);

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async {
    final currency = _sources.currency;
    if ((question.currency ?? currency) != currency) return _nothing;
    final item = _sources.services.where((s) => s.id == question.itemId).firstOrNull;
    if (item == null) return _nothing;
    final config = await _sources.stock.item(workspaceId, item.id);
    int? ownPrice;
    if (question.variantId case final id?) {
      final variant = (await _sources.stock.variants(workspaceId, item.id)).where((v) => v.id == id).firstOrNull;
      if (variant == null) return _nothing;
      ownPrice = variant.priceCents;
    }
    final conversions = await _sources.conversions(workspaceId);
    int? inUnit(int cents, {required bool own}) => _unitPrice(config, question.unit, cents, conversions, own: own);
    final list = inUnit(ownPrice ?? item.priceCents, own: ownPrice == null);
    // a variant with its own price takes no promotion of its item
    final promoted = ownPrice == null && _sources.promotionsOn && item.promotion.runsOn(_sources.today);
    final today = promoted ? inUnit(item.promotion.priceCents!, own: true) : list;
    if (list == null || today == null) return _nothing;
    return _chosen(list, today, _dealFor(question), agreedOf: (deal) => switch (deal.itemPrice('services', item.id)) {
      final cents? => inUnit(cents, own: false),
      null => null,
    });
  }

  /// The customer's deal in force on the document's date.
  NegotiationDeal? _dealFor(LinePriceQuestion question) {
    final member = question.memberId;
    if (member == null || !_sources.negotiationsOn) return null;
    final deal = _sources.dealOf(member);
    return deal == null || deal.validFrom.isAfter(question.onDate ?? _sources.today) ? null : deal;
  }

  /// The price of one [unit] made of [cents] per inventory unit; with [own] a unit's own price stands before the
  /// conversion. Null when the item does not convert to it. A service has one price whatever its line calls the unit.
  static int? _unitPrice(
    StockItemConfig? config,
    String unit,
    int cents,
    List<UnitConversion> conversions, {
    required bool own,
  }) => config == null || !config.stockable
      ? cents
      : unitPriceCents(
          itemPriceCents: cents,
          unit: unit,
          inventoryUnit: config.inventoryUnit,
          itemUnits: [
            for (final u in config.units)
              if (own) u else StockUnitDraft(unit: u.unit, factorNum: u.factorNum, factorDen: u.factorDen),
          ],
          general: conversions,
        );

  /// The price the server chooses among [list], [today]'s and [deal]'s, with where it comes from.
  ConfiguredLinePrice _chosen(
    int list,
    int today,
    NegotiationDeal? deal, {
    required int? Function(NegotiationDeal deal) agreedOf,
  }) {
    final agreed = deal == null ? null : agreedOf(deal);
    final percent = deal?.discountPercent;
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
      ),
    );
  }

  /// [cents] as the server writes an amount: decimal text without trailing zeros.
  String _decimal(int cents) => _trimmed(amountInputText(cents, currency: _sources.currency, locale: 'en'));

  static String _trimmed(String text) => text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;
}

/// The document a line is priced for: its customer, its date, its currency (null: the business's) and the line the
/// customer accepted for one of its lines, when there is one.
typedef DemoPricedDocument = ({
  String workspaceId,
  String memberId,
  DateTime on,
  String? currency,
  StandaloneLine? Function(StandaloneLine line) acceptedOf,
});

/// The catalogue item or service of [line]; null for a line of neither.
String? _soldBy(StandaloneLine line) => line.itemId ?? line.serviceId;

/// What of a line its price was given for, the price included: two lines with the same facts were priced alike.
Object _facts(StandaloneLine l) =>
    (l.itemId, l.variantId, l.serviceId, l.unitCode, l.unitPrice, l.grossPrice, l.baseQuantity);

/// The price of the line [line] repeats as the customer accepted it, when nothing of it changed since.
LinePrice? _agreed(StandaloneLine line, LinePriceSource source, DemoPricedDocument document) {
  final accepted = document.acceptedOf(line);
  final price = accepted?.price;
  return accepted != null && price?.source == source && _facts(accepted) == _facts(line) ? price : null;
}

Future<ConfiguredLinePrice> _configured(LinePriceReader? prices, StandaloneLine line, DemoPricedDocument document) async =>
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
      ),
    ) ??
    const ConfiguredLinePrice(price: LinePrice.none);

/// The lines [sent] by a save, each with its price and where it comes from, as the server stores them; [stored] are the
/// draft's lines before. A line that does not say where its price comes from keeps what was stored for it while nothing
/// its price was given for changed, else its price counts as typed.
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
    final kept = had != null && _facts(had) == _facts(line) ? had.price : null;
    final source = (line.price ?? kept ?? LinePrice.manual).source;
    if (_soldBy(line) == null) {
      out.add(line.withPrice(LinePrice.none));
    } else if (source == LinePriceSource.manual) {
      out.add(line.withPrice(LinePrice.manual));
    } else if (_agreed(line, source, document) case final price?) {
      out.add(line.withPrice(price));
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
    if (_soldBy(line) == null || source == LinePriceSource.manual || _agreed(line, source, document) != null) continue;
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
};
