// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- where a commercial line or an engagement comes from, decoded once
// from the `kind` the server froze: a line's `source_ref` (#4162) and an
// engagement's `source_kind` (0852). The stored text stays on the row so a
// kind this app does not know is kept as written.

/// The commercial commitment or document something comes from.
enum CommercialSourceKind {
  /// An accepted quote.
  quote('quote'),

  /// A commercial commitment.
  commitment('commitment'),

  /// An issued invoice: behind a line it is the original of a correction.
  invoice('invoice'),

  /// Opened directly, without a quote or an invoice behind it.
  direct('direct'),

  /// A kind a newer server sent and this app does not know (#3730): never
  /// read as one of the kinds above.
  unknown('');

  const CommercialSourceKind(this.wire);

  /// The name the server stores.
  final String wire;

  /// The kinds a commercial line may name as its source in this version.
  static const Set<CommercialSourceKind> lineSources = {
    quote,
    commitment,
    invoice,
  };

  /// [raw] as this app reads it; a value it does not know is [unknown].
  static CommercialSourceKind fromWire(String? raw) {
    for (final k in values) {
      if (k != unknown && k.wire == raw) return k;
    }
    return unknown;
  }
}
