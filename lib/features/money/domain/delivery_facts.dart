// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a delivery needs to know beside the lines of its document (goods_delivery_facts_v1): the first and the last day that
// may be said, the places its goods lie in, how each line is tracked, and what left on each delivery. The days are the
// server's: the clock of the device decides nothing here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity, JsonReader;

import 'delivery_unit_codes.dart';

export 'delivery_unit_codes.dart';

/// A place that holds goods still to deliver, with the lines it could serve.
class DeliveryPlace {
  const DeliveryPlace({required this.id, required this.code, required this.name, this.lineIds = const {}});

  final String id;
  final String code;
  final String name;
  final Set<String> lineIds;

  /// What a person reads for it.
  String get title => name.isEmpty || name == code ? code : '$code · $name';
}

/// How one goods line is tracked today.
class LineTracking {
  const LineTracking({required this.itemId, this.variantId, this.byPiece = false, this.piecesPerUnit, this.named = false});

  final String itemId;
  final String? variantId;

  /// Whether every piece is named when it leaves; otherwise a lot may be named, and needs not be.
  final bool byPiece;

  /// How many pieces one of the line's unit is.
  final ExactQuantity? piecesPerUnit;

  /// Whether the document names the lot or the pieces of the line itself: nothing is named again.
  final bool named;

  /// How many pieces [quantity] of the line is; null when that is no whole number of pieces.
  int? piecesOf(ExactQuantity quantity) {
    final one = ExactQuantity.parse('1').micro;
    final product = quantity.micro * (piecesPerUnit?.micro ?? one);
    final whole = one * one;
    return product.remainder(whole) == BigInt.zero ? (product ~/ whole).toInt() : null;
  }
}

/// A lot or a piece that left on a delivery.
class DeliveredGoods {
  const DeliveredGoods({required this.deliveryId, required this.quantity, this.lot, this.expiresOn, this.tag, this.unit = ''});

  final String deliveryId;
  final ExactQuantity quantity;
  final String? lot;
  final DateTime? expiresOn;

  /// The code of the piece; null for goods of a lot.
  final String? tag;
  final String unit;
}

/// The answer of the server for one document.
class DeliveryFacts {
  const DeliveryFacts({
    this.today,
    this.since,
    this.salePlace,
    this.places = const [],
    this.lines = const {},
    this.delivered = const {},
    this.credited = const {},
    this.unitCodes = const {},
    this.deliveredUnitCodes = const {},
  });

  /// Reads goods_delivery_facts_v1; an answer of the wrong shape throws.
  factory DeliveryFacts.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'goods_delivery_facts');
    DeliveryPlace place(JsonReader p) => DeliveryPlace(
      id: p.string('id'),
      code: p.string('code'),
      name: p.stringOr('name'),
      lineIds: {for (final l in p.listOrAbsent('lines')) '$l'},
    );
    return DeliveryFacts(
      today: _day(r, 'today'),
      since: _day(r, 'since'),
      salePlace: switch (r.objectOrNull('sale_place')) { final p? => place(p), null => null },
      places: [for (final p in r.listOrAbsent('places')) place(JsonReader.of(p, context: 'goods_delivery_facts.places'))],
      lines: {
        for (final MapEntry(:key, :value) in _object(r.raw('lines')))
          key: switch (JsonReader.of(value, context: 'goods_delivery_facts.lines')) {
            final l => LineTracking(
              itemId: l.string('item_id'),
              variantId: l.stringOrNull('variant_id'),
              byPiece: l.boolOr('by_piece', fallback: false),
              piecesPerUnit: switch (l.stringOrNull('pieces_per_unit')) { final n? => ExactQuantity.parse(n), null => null },
              named: l.boolOr('named', fallback: false),
            ),
          },
      },
      delivered: {
        for (final MapEntry(:key, :value) in _object(r.raw('delivered')))
          key: [
            if (value is List)
              for (final e in value)
                switch (JsonReader.of(e, context: 'goods_delivery_facts.delivered')) {
                  final d => DeliveredGoods(
                    deliveryId: d.string('delivery_id'),
                    quantity: ExactQuantity.parse(d.string('quantity')),
                    lot: d.stringOrNull('lot'),
                    expiresOn: _day(d, 'expires_on'),
                    tag: d.stringOrNull('tag'),
                    unit: d.stringOr('unit'),
                  ),
                },
          ],
      },
      credited: {
        for (final MapEntry(:key, :value) in _object(r.raw('credited'))) key: ExactQuantity.parse('$value'),
      },
      unitCodes: _unitCodesOf(r),
      deliveredUnitCodes: _deliveredUnitCodesOf(r),
    );
  }

  final DateTime? today;

  /// The first day a delivery may say; null when the document names none.
  final DateTime? since;

  /// The place goods leave from without a choice.
  final DeliveryPlace? salePlace;
  final List<DeliveryPlace> places;

  /// The tracked lines, by line id.
  final Map<String, LineTracking> lines;

  /// What left of each line, by line id.
  final Map<String, List<DeliveredGoods>> delivered;

  /// How much of a line was credited before it left, by line id: it is not left to deliver. A server that does not say it
  /// yet names none.
  final Map<String, ExactQuantity> credited;

  /// The lines whose units bear a code of the customer each, by line id.
  final Map<String, UnitCodesAsked> unitCodes;

  /// The codes that left on each line, by line id.
  final Map<String, List<DeliveredUnitCodes>> deliveredUnitCodes;

  /// The codes the units of [lineId] bear on the delivery [deliveryId]; none when it recorded none.
  List<String> codesOn(String deliveryId, String lineId) => [
    for (final entry in deliveredUnitCodes[lineId] ?? const <DeliveredUnitCodes>[])
      if (entry.deliveryId == deliveryId) ...entry.codes,
  ];

  /// Whether a person has to enter codes of the customer before [lineIds] can leave.
  bool needsUnitCodes(Iterable<String> lineIds) => lineIds.any(unitCodes.containsKey);

  /// The places to ask about for [lineIds]: every one that holds some of them, none when they lie in the usual place alone.
  List<DeliveryPlace> choicesFor(Iterable<String> lineIds) {
    final holding = [for (final p in places) if (lineIds.any(p.lineIds.contains)) p];
    return holding.every(_isUsual) ? const [] : holding;
  }

  /// Where [lineIds] leave from: the place [chosen] by its id while it holds some of them, else the only one that does.
  /// Null when the server takes the usual place, or when the person still has to choose ([mustChoose]).
  DeliveryPlace? placeFor(Iterable<String> lineIds, String? chosen) {
    final choices = choicesFor(lineIds);
    return choices.where((p) => p.id == chosen).firstOrNull ?? (choices.length == 1 ? choices.single : null);
  }

  /// Whether the place has to be said for [lineIds]: several hold them, and the usual one is none of these.
  bool mustChoose(Iterable<String> lineIds) {
    final choices = choicesFor(lineIds);
    return choices.length > 1 && !choices.any(_isUsual);
  }

  /// Whether a person has to name pieces before [lineIds] can leave: one is kept piece by piece and names none itself.
  bool needsPieces(Iterable<String> lineIds) => lineIds.any((id) => switch (lines[id]) {
    final line? => line.byPiece && !line.named,
    null => false,
  });

  /// Whether [place] is the one goods leave from without a choice.
  bool _isUsual(DeliveryPlace place) => place.id == salePlace?.id;

  /// Which lines ask for a code of the customer on each unit; an answer without the key asks for none.
  static Map<String, UnitCodesAsked> _unitCodesOf(JsonReader r) => {
    for (final MapEntry(:key, :value) in _object(r.raw('unit_codes')))
      key: switch (JsonReader.of(value, context: 'goods_delivery_facts.unit_codes')) {
        final u => UnitCodesAsked(codesPerUnit: ExactQuantity.parse(u.string('codes_per_unit')), unit: u.stringOr('unit')),
      },
  };

  /// The codes that left, by line; an answer without the key recorded none.
  static Map<String, List<DeliveredUnitCodes>> _deliveredUnitCodesOf(JsonReader r) => {
    for (final MapEntry(:key, :value) in _object(r.raw('delivered_unit_codes')))
      key: [
        if (value is List)
          for (final e in value)
            switch (JsonReader.of(e, context: 'goods_delivery_facts.delivered_unit_codes')) {
              final d => DeliveredUnitCodes(
                deliveryId: d.string('delivery_id'),
                deliveredOn: _day(d, 'delivered_on'),
                codes: [for (final code in d.listOrAbsent('codes')) '$code'],
              ),
            },
      ],
  };

  static DateTime? _day(JsonReader r, String key) => switch (r.stringOrNull(key)) { final d? => DateTime.parse(d), null => null };

  static Iterable<MapEntry<String, Object?>> _object(Object? raw) =>
      raw is Map ? raw.entries.map((e) => MapEntry('${e.key}', e.value as Object?)) : const [];
}
