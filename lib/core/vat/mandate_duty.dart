// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the duty an e-invoicing mandate sets, in core: the money
// mandates and the workspace's setup obligations both read it.

/// #2358 — what a national e-invoicing mandate obliges a business to do.
enum MandateDuty {
  /// Every business must be able to RECEIVE structured e-invoices.
  receiveAll('receive_all'),

  /// Large and mid-sized businesses must ISSUE them (FR: GE/ETI; DE:
  /// turnover above EUR 800 000; PL: the large taxpayers).
  issueLarge('issue_large'),

  /// Every business must issue them.
  issueAll('issue_all'),

  /// Transactions outside the domestic B2B flow, and the payment data of
  /// services, must be reported (FR e-reporting).
  eReporting('e_reporting'),

  /// Every invoice record must be hash-chained and reportable to the
  /// tax administration (ES Verifactu).
  invoiceRecords('invoice_records');

  const MandateDuty(this.wire);

  /// The duty's name in a `mandate` row.
  final String wire;

  /// [raw] as a named duty; null: one this build does not know.
  static MandateDuty? fromWire(String raw) {
    for (final d in values) {
      if (d.wire == raw) return d;
    }
    return null;
  }
}
