// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the goods of a delivery belong: the home place of each line's variant or item, else the one place of the
// business that receives from suppliers.

/// The place proposed for each line of a delivery.
class PutAwayHomes {
  const PutAwayHomes({this.lines = const {}, this.variants = const {}, this.receiving});

  /// The home place of the item each line names, by line number.
  final Map<int, String> lines;

  /// The home place of a variant that has one of its own, by variant id.
  final Map<String, String> variants;

  /// The only place that receives from suppliers; null when there is none or more than one.
  final String? receiving;

  /// The place of line [lineNo], counted as [variantId]: the variant's home, the item's, then the receiving place;
  /// null: the person chooses.
  String? of(int lineNo, String? variantId) => variants[variantId] ?? lines[lineNo] ?? receiving;
}
