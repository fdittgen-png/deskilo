// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What buying and selling an item will do to the stock and the money, worked out from the draft of its form before anything
// is saved. The answer holds numbers and codes; the words are the form's.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// One step of the example: goods that arrive, or one that is sold.
class ItemExampleLine {
  const ItemExampleLine({required this.arrives, required this.quantity, required this.unit, this.holds, this.stock, this.amountMinor, this.earnedMinor});

  /// Whether the goods arrive; else one is sold.
  final bool arrives;

  /// How many, as an exact number.
  final String quantity;

  /// The code of the unit they come in.
  final String unit;

  /// How many of the counted unit one of [unit] holds; null where it is the counted unit itself.
  final String? holds;

  /// What is in stock afterwards; null where none is kept, or where more would leave than is there.
  final String? stock;

  /// What the customer pays; null for goods that arrive, and where it is not known.
  final int? amountMinor;

  /// What is left of it before VAT after the buying price; null where that price is not known or not for this person.
  final int? earnedMinor;

  /// Reads a line of the answer.
  static ItemExampleLine fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'item_example_v1.lines');
    return ItemExampleLine(
      arrives: r.string('kind') == 'arrives',
      quantity: r.string('quantity'),
      unit: r.string('unit'),
      holds: r.stringOrNull('holds'),
      stock: r.stringOrNull('stock'),
      amountMinor: r.intOrNull('amount_minor'),
      earnedMinor: r.intOrNull('earned_minor'),
    );
  }
}

/// What a hint is about.
enum ItemExampleHintKind {
  /// A pack costs more than its single pieces.
  packDearer('pack_dearer'),

  /// The price before VAT is under the buying price.
  underCost('under_cost'),

  /// A pack holds no whole number of the counted unit.
  remainder('remainder'),

  /// A special offer of today counts in the example.
  promotion('promotion'),

  /// A hint of a later server: it is not shown.
  unknown('');

  const ItemExampleHintKind(this.wire);
  final String wire;

  /// The hint the server names [wire].
  static ItemExampleHintKind of(String wire) => values.firstWhere((k) => k.wire == wire, orElse: () => unknown);
}

/// A field of the draft that could not be read. The server names a row with its number and column; the form names the kind.
enum ItemExampleField {
  price('price'),
  size('variant'),
  cost('cost'),
  vatRate('vat_rate_id'),
  group('group_id'),
  inventoryUnit('inventory_unit'),
  saleUnit('sale_unit'),
  purchaseUnit('purchase_unit'),
  part('components'),

  /// A row of the packs.
  pack('units'),

  /// A field a later server names.
  unknown('');

  const ItemExampleField(this.wire);
  final String wire;

  /// The field the server names [wire], as in `units[0].factor_num`.
  static ItemExampleField of(String wire) => values.firstWhere((f) => f.wire == wire.split(RegExp(r'[\[.]')).first, orElse: () => unknown);
}

/// Something worth a second look before saving; never a refusal.
class ItemExampleHint {
  const ItemExampleHint({required this.kind, this.unit, this.amountMinor, this.otherMinor, this.num, this.den});

  final ItemExampleHintKind kind;

  /// The code of the unit the hint is about; null where it is about the item, and where the answer left it out.
  final String? unit;

  /// The amount the hint is about, and the one it is compared with; null where the answer left it out, which is no zero.
  final int? amountMinor;
  final int? otherMinor;

  /// The factor that leaves a remainder; null for the other kinds.
  final int? num;
  final int? den;

  /// Reads a hint of the answer.
  static ItemExampleHint fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'item_example_v1.hints');
    return ItemExampleHint(
      kind: ItemExampleHintKind.of(r.string('code')),
      unit: r.stringOrNull('unit'),
      amountMinor: r.intOrNull('amount_minor'),
      otherMinor: r.intOrNull('other_minor'),
      num: r.intOrNull('num'),
      den: r.intOrNull('den'),
    );
  }
}

/// What leaves the stock of another item when one is sold.
typedef ItemExamplePart = ({String name, String quantity, String unit});

/// The whole example.
class ItemExample {
  const ItemExample({this.lines = const [], this.hints = const [], this.parts = const [], this.unreadable = const []});

  final List<ItemExampleLine> lines;
  final List<ItemExampleHint> hints;
  final List<ItemExamplePart> parts;

  /// The fields of the draft that could not be read; with one of them there are no lines.
  final List<ItemExampleField> unreadable;

  /// Reads the answer of the server; one of another shape throws and is never shown as an empty example.
  static ItemExample fromJson(Object? json) {
    if (json is! Map) throw const FormatException('item_example_v1 did not answer an object');
    List<Object?> list(String key) => json[key] is List ? json[key] as List<Object?> : throw FormatException('item_example_v1 answered no list of $key');
    return ItemExample(
      lines: [for (final l in list('lines')) ItemExampleLine.fromJson(l)],
      hints: [for (final h in list('hints')) ItemExampleHint.fromJson(h)],
      parts: [
        for (final p in list('parts'))
          if (JsonReader.of(p, context: 'item_example_v1.parts') case final r) (name: r.string('name'), quantity: r.string('quantity'), unit: r.string('unit')),
      ],
      unreadable: [for (final f in list('unreadable')) ItemExampleField.of('$f')],
    );
  }
}
