// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who sends goods that cross a border, in the server's words.

/// Who sends goods that cross a border.
enum GoodsSender {
  business('business'),
  customer('customer'),

  /// A carrier the business ordered.
  carrierBusiness('carrier_business'),

  /// A carrier the customer ordered.
  carrierCustomer('carrier_customer');

  const GoodsSender(this.wire);

  /// The server's word.
  final String wire;

  /// The sender the server calls [word]; null for a word this app does not know.
  static GoodsSender? of(String word) => values.where((s) => s.wire == word).firstOrNull;
}
