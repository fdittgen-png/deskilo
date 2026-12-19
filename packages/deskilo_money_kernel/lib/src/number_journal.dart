// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a number series numbers, decoded once from the stored `journal` text of
// `number_sequences` (0164).

/// What a number series numbers.
enum NumberJournal {
  invoice('invoice'),
  creditNote('credit_note'),
  vatDeclaration('vat_declaration'),
  member('member'),
  payment('payment'),

  /// #4996 — a quotation and a sales order: numbered when they are created.
  quote('quote'),
  order('order'),

  /// #5002 — a purchase order: numbered when it is sent to its supplier; a draft has none.
  purchaseOrder('purchase_order'),

  /// A series a newer server keeps and this app does not know: it is named
  /// neutrally, never as one of the series above.
  unknown('');

  const NumberJournal(this.wire);

  /// The name the server stores.
  final String wire;

  /// The series every workspace has, in the order the settings screen lists
  /// them side by side, so nobody can miss that two share one.
  static List<NumberJournal> get offered => [
    for (final j in values)
      if (j != unknown) j,
  ];

  /// [raw] as this app reads it; a name it does not know is [unknown].
  static NumberJournal fromWire(String? raw) {
    for (final j in offered) {
      if (j.wire == raw) return j;
    }
    return unknown;
  }
}
