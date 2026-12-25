// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of "Enter what is on your shelves": which place a line starts with, what is missing in a line, what its
// goods cost, and how the lines are cut into requests. Pure: the page asks, the server decides.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/format/decimal_input.dart';
import 'item_group_params.dart';
import 'stock_config.dart';
import 'stock_operations.dart';

/// The most lines one request books.
const int _linesPerRequest = 200;

/// The largest cost of a line that is exact on every platform, in minor units.
final BigInt _largestMinor = BigInt.from(9007199254740991);

/// One item that never moved, or one variant of it: a line of the page.
class StockOpeningItem {
  const StockOpeningItem({
    required this.itemId,
    required this.name,
    required this.unit,
    required this.tracking,
    this.variantId,
    this.variantLabel,
    this.code,
    this.homePlaceId,
    this.perPiece = false,
  });

  final String itemId;
  final String name;

  /// The unit the item is kept in: the quantity and the cost of one are said in it.
  final String unit;
  final ItemTracking tracking;
  final String? variantId;
  final String? variantLabel;

  /// The number on the item: its first barcode; null when it has none.
  final String? code;

  /// Where the variant or the item belongs; null when nobody has said it.
  final String? homePlaceId;

  /// Every piece carries a tag of its own: the quantity is the number of tags read.
  final bool perPiece;

  /// What tells this line from the others.
  String get key => variantId == null ? itemId : '$itemId/$variantId';
}

/// What a person has typed into one line, as it stands in the fields.
class StockOpeningTyped {
  const StockOpeningTyped({
    this.quantity = '',
    this.unitCost = '',
    this.placeId,
    this.lotCode = '',
    this.expiresOn,
    this.pieces = const [],
  });

  final String quantity;

  /// What one unit cost before VAT; empty: nobody knows it.
  final String unitCost;
  final String? placeId;
  final String lotCode;

  /// `YYYY-MM-DD`.
  final String? expiresOn;
  final List<String> pieces;
}

/// What keeps a line from being sent.
enum StockOpeningProblem { quantity, place, lotCode, expiry, unitCost }

/// What a line reads as: the [line] that is sent, or its [problem], or neither when no quantity was entered.
typedef StockOpeningRead = ({StockOpeningLine? line, StockOpeningProblem? problem});

/// The place a line starts with: the [home] of the item, else the only one of [places], else none (the person picks).
String? stockOpeningPlace({required String? home, required List<String> places}) => places.contains(home)
    ? home
    : places.length == 1
    ? places.single
    : null;

/// What [quantity] units cost at [unitCost] each, in minor units of [currency]: rounded once, half away from zero;
/// null when it is too large to be an amount.
@visibleForTesting
int? stockOpeningTotalMinor(ExactQuantity quantity, ExactQuantity unitCost, String currency) {
  final one = BigInt.from(10).pow(exactQuantityScale);
  final divisor = one * one;
  final scaled = quantity.micro * unitCost.micro * BigInt.from(Currencies.minorPerMajor(currency));
  final minor = (scaled + divisor ~/ BigInt.two) ~/ divisor;
  return minor > _largestMinor ? null : minor.toInt();
}

/// Reads what was [typed] for [item], numbers in the person's [locale] and the cost in [currency]. A line without a
/// quantity is nothing to send, whatever else stands in it.
StockOpeningRead readStockOpening(
  StockOpeningItem item,
  StockOpeningTyped typed, {
  required String locale,
  required String currency,
}) {
  StockOpeningRead refused(StockOpeningProblem problem) => (line: null, problem: problem);
  final entered = item.perPiece ? (typed.pieces.isEmpty ? '' : '${typed.pieces.length}') : typed.quantity.trim();
  if (entered.isEmpty) return (line: null, problem: null);
  final quantity = exactQuantityFromInput(entered, locale: locale).value;
  if (quantity == null || quantity.isZero) return refused(StockOpeningProblem.quantity);
  final place = typed.placeId;
  if (place == null) return refused(StockOpeningProblem.place);
  final lot = typed.lotCode.trim();
  if (item.tracking.asksLot && lot.isEmpty) return refused(StockOpeningProblem.lotCode);
  if (item.tracking.asksExpiry && typed.expiresOn == null) return refused(StockOpeningProblem.expiry);
  int? total;
  if (typed.unitCost.trim().isNotEmpty) {
    final cost = exactQuantityFromInput(typed.unitCost, locale: locale).value;
    total = cost == null ? null : stockOpeningTotalMinor(quantity, cost, currency);
    if (total == null) return refused(StockOpeningProblem.unitCost);
  }
  return (
    line: StockOpeningLine(
      itemId: item.itemId,
      variantId: item.variantId,
      quantity: quantity.text,
      toLocationId: place,
      totalCostMinor: total,
      lotCode: lot.isEmpty ? null : lot,
      expiresOn: typed.expiresOn,
      tags: [...typed.pieces],
    ),
    problem: null,
  );
}

/// Whether a quantity stands in the line of [item], and what the line costs in minor units of [currency] (null: not
/// known): what the page adds up while a person types, before the place or the lot is there.
({bool entered, int? totalMinor}) stockOpeningWorth(
  StockOpeningItem item,
  StockOpeningTyped typed, {
  required String locale,
  required String currency,
}) {
  final line = readStockOpening(
    item,
    StockOpeningTyped(
      quantity: typed.quantity,
      unitCost: typed.unitCost,
      pieces: typed.pieces,
      // what a line still lacks does not change what it is worth
      placeId: '-',
      lotCode: '-',
      expiresOn: '-',
    ),
    locale: locale,
    currency: currency,
  ).line;
  return (entered: line != null, totalMinor: line?.totalCostMinor);
}

/// [lines] cut into the requests that book them, in their order.
List<List<T>> stockOpeningRequests<T>(List<T> lines) => [
  for (var at = 0; at < lines.length; at += _linesPerRequest)
    lines.sublist(at, (at + _linesPerRequest).clamp(0, lines.length)),
];

/// The line of a request the server's refusal [error] names, counted from 0; null when it names none.
int? stockOpeningRefusedLine(Object error) => switch (error) {
  StockConfigRefused(:final field) => int.tryParse(RegExp(r'^lines\[(\d+)\]').firstMatch(field)?.group(1) ?? ''),
  // the detail of a refused piece counts the lines from 1
  StockTagRefused(:final line?) => line - 1,
  _ => null,
};
