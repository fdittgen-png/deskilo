// SPDX-License-Identifier: AGPL-3.0-or-later
/// #5002 -- the book reports an accounting export offers, decoded from their format id once, here.
enum BookReport {
  generalLedger('general_ledger'),
  trialBalance('trial_balance'),
  journals('journals');

  const BookReport(this.id);

  final String id;

  /// The report [formatId] names; null for any other format.
  static BookReport? of(String formatId) => values.where((r) => r.id == formatId).firstOrNull;
}
