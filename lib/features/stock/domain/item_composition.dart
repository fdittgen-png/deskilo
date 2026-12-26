// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an item is made of: a dish, a kit. A saved composition is a revision that is never changed; a change is the next one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'exact_quantity_read.dart';
import 'stock_refusal.dart';

/// One component of a saved composition: what goes into one inventory unit of the composed item.
class CompositionPart {
  const CompositionPart({
    required this.itemId,
    required this.itemName,
    required this.quantity,
    required this.unit,
    required this.wastePercent,
    this.variantId,
    this.variantLabel,
  });

  /// Reads a component as `item_compositions_v1` answers it.
  factory CompositionPart.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'item_compositions_v1.parts');
    return CompositionPart(
      itemId: r.string('item_id'),
      itemName: r.string('item_name'),
      variantId: r.stringOrNull('variant_id'),
      variantLabel: r.stringOrNull('variant_label'),
      quantity: r.exactQuantity('quantity'),
      unit: r.string('unit'),
      wastePercent: r.exactQuantity('waste_percent'),
    );
  }

  final String itemId;
  final String itemName;
  final String? variantId;
  final String? variantLabel;
  final ExactQuantity quantity;
  final String unit;

  /// What is lost on the way, in percent, added on top of [quantity].
  final ExactQuantity wastePercent;

  /// The component as a form holds it.
  CompositionPartDraft get draft =>
      CompositionPartDraft(itemId: itemId, variantId: variantId, quantity: quantity, unit: unit, wastePercent: wastePercent);
}

/// The newest revision of what an item ([variantId] null) or one of its variants is made of.
class ItemComposition {
  const ItemComposition({required this.variantId, required this.revision, required this.parts, this.enoughSaid = false, this.enoughFor});

  /// Reads one entry of `item_compositions_v1`.
  factory ItemComposition.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'item_compositions_v1');
    return ItemComposition(
      variantId: r.stringOrNull('variant_id'),
      revision: r.integer('revision'),
      parts: [for (final p in r.list('parts')) CompositionPart.fromJson(p)],
      enoughSaid: json is Map && json.containsKey('enough_for'),
      enoughFor: r.intOrNull('enough_for'),
    );
  }

  final String? variantId;
  final int revision;

  /// Empty: the composition was taken away.
  final List<CompositionPart> parts;

  /// Whether the server told how many can be made: it does so only to who may see the stock.
  final bool enoughSaid;

  /// How many can still be made; null while [enoughSaid] when a component's unit lost its conversion.
  final int? enoughFor;
}

/// A component as it is typed: what is missing is null, and an amount that is no number is null too.
class CompositionPartDraft {
  const CompositionPartDraft({this.itemId, this.variantId, this.quantity, this.unit = '', this.wastePercent});

  final String? itemId;
  final String? variantId;
  final ExactQuantity? quantity;
  final String unit;
  final ExactQuantity? wastePercent;

  /// The component as `save_item_composition_v1` takes it, numbers as text.
  Map<String, Object?> toJson() => {
    'item_id': itemId,
    'variant_id': variantId,
    'quantity': quantity?.text,
    'unit': unit,
    'waste_percent': (wastePercent ?? ExactQuantity.zero).text,
  };
}

/// What a form can refuse of the components [parts] of [itemId] before the server is asked, by the field the server names.
Map<String, StockRefusal> checkComposition(String itemId, List<CompositionPartDraft> parts) {
  final problems = <String, StockRefusal>{};
  final seen = <(String, String?)>{};
  final hundred = ExactQuantity.parse('100');
  for (final (n, p) in parts.indexed) {
    final item = p.itemId;
    if (item == null) {
      problems['parts[$n].item_id'] = StockRefusal.required;
    } else if (item == itemId) {
      problems['parts[$n].item_id'] = StockRefusal.compositionInsideItself;
    } else if (!seen.add((item, p.variantId))) {
      problems['parts[$n].item_id'] = StockRefusal.compositionTwice;
    }
    final quantity = p.quantity;
    if (quantity == null || quantity <= ExactQuantity.zero) problems['parts[$n].quantity'] = StockRefusal.compositionQuantity;
    final waste = p.wastePercent;
    if (waste == null || waste < ExactQuantity.zero || waste >= hundred) problems['parts[$n].waste_percent'] = StockRefusal.compositionWaste;
  }
  return problems;
}

/// What items are made of, behind the port: the Demo keeps its own in memory.
abstract interface class ItemCompositions {
  /// The newest revision for the item [itemId] and for each variant that has its own.
  Future<List<ItemComposition>> compositions(String workspaceId, String itemId);

  /// Writes the next revision for [itemId], or for its variant [variantId], and answers its number. [expectedRevision] is
  /// the one that was read, 0 for none. No [parts]: the composition is taken away.
  Future<int> save(
    String workspaceId, {
    required String itemId,
    required String? variantId,
    required int expectedRevision,
    required String requestId,
    required List<CompositionPartDraft> parts,
  });
}
