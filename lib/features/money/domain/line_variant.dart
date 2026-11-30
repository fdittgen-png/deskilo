// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4544 -- a variant of a stocked item as a sales line offers it: the value of each dimension it varies by, in one label
// (`Colour: Red · Size: M`), and its own price when it has one. The stock owns variants; the money feature reads them through
// `itemVariantsProvider` and never imports the stock.
import 'package:meta/meta.dart';

@immutable
class LineVariant {
  const LineVariant({required this.id, required this.label, this.priceCents});

  final String id;
  final String label;

  /// The variant's own price in minor units; null = the item's.
  final int? priceCents;
}
