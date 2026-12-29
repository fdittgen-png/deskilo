// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The variant a line of a purchase order names, while the order is typed.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'purchase_order_line.dart';

/// What a line being typed says of its variant: the chosen one, and the one it was stored with, which keeps its name here because a
/// variant out of use is no longer offered.
class OrderLineVariant {
  /// A line that names no variant and had none.
  const OrderLineVariant.none() : id = null, keptId = null, keptName = '', changed = false;

  /// What the stored [line] has.
  OrderLineVariant.of(PurchaseOrderLine line) : id = line.variantId, keptId = line.variantId, keptName = line.variant, changed = false;

  const OrderLineVariant._(this.id, this.keptId, this.keptName, {required this.changed});

  /// The variant that is ordered; null while it is open.
  final String? id;

  /// The variant the line was stored with, and its name.
  final String? keptId;
  final String keptName;

  /// Whether the person said something of the variant: another one, none, or another item.
  final bool changed;

  /// The line with the variant [id] chosen; null leaves it open.
  OrderLineVariant choosing(String? id) => OrderLineVariant._(id, keptId, keptName, changed: true);

  /// The line with another item: no variant of the item before belongs to it.
  static const OrderLineVariant ofAnotherItem = OrderLineVariant._(null, null, '', changed: true);
}

/// [description] with the [variant] behind it, as the sales documents write it ("Shirt · Colour: Red"); once, also where the
/// description says it already.
String withVariantName(String description, String variant) =>
    variant.isEmpty || description.contains(variant) ? description : [if (description.isNotEmpty) description, variant].join(' · ');
