// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What kind an order is: a sales order, a return order (goods taken back from
// an order the customer already had), a project order (an order for one of the
// business's projects) or a retail order (taken at the counter for later). The
// server keeps the kind on the order and decides every rule of it; the app
// sends it as keys of the order's header and reads it back. Nothing here checks
// what a return order may take back.
library;

/// What kind an order is, by the word the server stores (`order_type`).
enum OrderType {
  sales('sales'),
  returnOrder('return'),
  project('project'),
  retail('retail');

  const OrderType(this.wire);

  /// The word the server stores and the header key [OrderTypeKeys.type] carries.
  final String wire;

  /// The kind [wire] names. None (a server before the kinds, or a header that
  /// names none) is a sales order, the kind the server gives every order that
  /// names no other; so is a word this app does not know yet.
  static OrderType of(Object? wire) {
    for (final t in values) {
      if (t.wire == wire) return t;
    }
    return sales;
  }
}

/// The keys of an order's header that carry its kind. The server takes them
/// out of the header and writes them on the order itself; the order's JSON
/// answers them at its top level.
abstract final class OrderTypeKeys {
  /// The kind, as [OrderType.wire].
  static const type = 'order_type';

  /// The order a return order takes goods back from.
  static const returnsOrder = 'returns_order_id';

  /// The project a project order is for.
  static const project = 'project_id';
}
