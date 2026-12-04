// SPDX-License-Identifier: AGPL-3.0-or-later
/// #4371 -- the adapters the registry names (`counter_adapters()`); one the app does not know is null.
enum TillAdapter {
  counterReceipt('counter_receipt_v1'),
  fiskalySignDe('fiskaly_sign_de_v2'),

  /// The French till journal: the technical conditions of an unalterable journal, never a certification.
  iscaFr('isca_fr_v1');

  const TillAdapter(this.wire);
  final String wire;

  static TillAdapter? fromWire(String raw) => values.where((a) => a.wire == raw).firstOrNull;
}
