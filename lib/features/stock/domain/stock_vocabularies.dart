// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the stock's wire vocabularies a screen names, as enums: why goods moved, what kind of place holds them and what a
// place is for. The server keeps them as text; a value a newer server sends reads as `unknown` and is shown as it came.

/// Why a stock movement happened (`stock_movements.reason`).
enum StockMoveReason {
  receipt('receipt'),
  transfer('transfer'),
  sale('sale'),
  loss('loss'),
  consumption('consumption'),
  adjustment('adjustment'),
  opening('opening'),
  returnIn('return_in'),
  returnOut('return_out'),

  /// A reason a newer server sent.
  unknown('');

  const StockMoveReason(this.wire);
  final String wire;

  static StockMoveReason of(String? wire) =>
      values.firstWhere((r) => r != unknown && r.wire == wire, orElse: () => unknown);
}

/// What a stock movement can have been caused by; [wire] names it among the causes of a movement.
enum StockCause {
  receiptLine('receipt_line'),
  purchaseLine('purchase_line'),
  event('event'),
  invoice('invoice');

  const StockCause(this.wire);

  final String wire;

  /// The field of a movement that carries the id of this cause.
  String get column => '${wire}_id';
}

/// What kind of place a stock place is (`stock_places.kind`), from the site down to the bin.
enum StockPlaceKind {
  site,
  warehouse,
  zone,
  aisle,
  bay,
  shelf,
  bin,

  /// A kind a newer server sent.
  unknown;

  static StockPlaceKind of(String? wire) =>
      values.firstWhere((k) => k != unknown && k.name == wire, orElse: () => unknown);
}

/// What a place is for when goods are picked (`stock_places.pick_role`): picked from, or held in reserve.
enum StockPlaceRole {
  reserve,

  /// Picked from, and any role this app does not know.
  picking;

  static StockPlaceRole of(String? wire) => wire == reserve.name ? reserve : picking;
}
