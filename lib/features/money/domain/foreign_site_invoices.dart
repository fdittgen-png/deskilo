// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// One invoice or credit note issued from a site that needs a business of its own, as the invoice froze its seller.
class ForeignSiteInvoice {
  const ForeignSiteInvoice({
    required this.id,
    required this.number,
    required this.day,
    required this.site,
    required this.country,
    required this.amountCents,
    required this.currency,
    this.voided = false,
  });

  final String id;
  final String number;

  /// The day of issue where the business is, as `2025-02-01`.
  final String day;

  /// The site's name on the day of issue; it stays when the site is removed.
  final String site;

  /// The ISO 3166 country the invoice was issued from.
  final String country;
  final int amountCents;
  final String currency;
  final bool voided;

  /// One row of the server's list.
  factory ForeignSiteInvoice.fromRow(Map<String, dynamic> row) {
    final r = JsonReader.of(row);
    return ForeignSiteInvoice(
      id: r.stringOr('id'),
      number: r.stringOr('number'),
      day: r.stringOr('day'),
      site: r.stringOr('site'),
      country: r.stringOr('country'),
      amountCents: row['amount_cents'] as int? ?? 0,
      currency: r.stringOr('currency'),
      voided: r.isTrue('voided'),
    );
  }
}

/// The invoices read so far, newest first.
class ForeignSiteInvoicePage {
  const ForeignSiteInvoicePage({this.total = 0, this.rows = const [], this.next});

  /// How many there are, those not read yet included.
  final int total;
  final List<ForeignSiteInvoice> rows;

  /// The invoice the next page continues after; null when there is no more.
  final String? next;

  /// This page with [later], the one that follows it.
  ForeignSiteInvoicePage followedBy(ForeignSiteInvoicePage later) =>
      ForeignSiteInvoicePage(total: later.total, rows: [...rows, ...later.rows], next: later.next);
}

/// Reads the invoices issued from a site that needs a business of its own.
abstract interface class ForeignSiteInvoicesRepository {
  /// The page after the invoice [before], the first one without it; null when this server has no such list or the
  /// reader may not see it.
  Future<ForeignSiteInvoicePage?> fetchPage(String workspaceId, {String? before});
}
