// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One revision of a sales order as the server answers it: a draft that is still worked on, or what a confirmation froze.
// Nothing here computes an amount.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import 'customer_item_code.dart';
import 'customer_order_header.dart';
import 'customer_quote.dart' show QuoteTotals;
import 'customer_quote_lines.dart';
import 'goods_abroad.dart';
import 'order_dates.dart';
import 'order_line_origin.dart';
import 'standalone_invoice.dart';

/// One revision of an order: the working draft (editable at its version) or a
/// confirmed one (frozen: the lines are its snapshot).
@immutable
class OrderRevision {
  const OrderRevision({
    required this.revision,
    required this.confirmed,
    required this.draftVersion,
    required this.orderedOn,
    required this.requestedOn,
    required this.buyerReference,
    required this.notes,
    required this.lines,
    required this.totals,
    required this.superseded,
    this.amounts = const [],
    this.frozen = const [],
    this.paymentTermProfileId,
    this.header = const CustomerOrderHeader(),
    this.taxPlaceWarning = false,
    this.goodsAbroad,
    this.currency,
    this.lineOrigins = const {},
    this.lineDates = const {},
    this.acceptedLines = const {},
    this.missing = const [],
    this.lineCustomerCodes = const {},
    this.customerCodesFrozen = false,
  });

  factory OrderRevision.fromJson(JsonReader r) {
    final confirmed = r.stringOr('status') == 'confirmed';
    // A CONFIRMED revision is the invoice line snapshot the issuer froze,
    // decoded once by the package; the working draft keeps the lines as entered.
    final frozen = confirmed
        ? [
            for (final (i, l) in r.objects('lines', (row) => invoiceLineFromSnapshot(row.json)).indexed)
              requireFrozenLine(l, i),
          ]
        : const <InvoiceLine>[];
    final requested = r.stringOrNull('requested_on');
    return OrderRevision(
      revision: r.integer('revision'),
      confirmed: confirmed,
      draftVersion: r.integer('draft_version'),
      orderedOn: DateTime.parse(r.string('ordered_on')),
      requestedOn: requested == null ? null : DateTime.parse(requested),
      buyerReference: r.stringOr('buyer_reference'),
      notes: r.stringOr('notes'),
      lines: revisionLinesOf(r, confirmed ? frozen : null),
      amounts: [for (final l in frozen) QuoteLineAmounts.of(l)],
      totals: r.objectOrNull('totals') == null ? null : QuoteTotals.fromJson(r.objectOrNull('totals')!),
      superseded: r.isTrue('superseded'),
      frozen: frozen,
      paymentTermProfileId: r.stringOrNull('payment_term_profile_id'),
      header: CustomerOrderHeader.fromJson(r.raw('header')),
      taxPlaceWarning: r.isTrue('tax_place_warning'),
      goodsAbroad: GoodsAbroad.of(r.raw('goods_abroad')),
      currency: r.stringOrNull(CustomerOrderHeader.currencyKey) ??
          r.objectOrNull('totals')?.stringOrNull(CustomerOrderHeader.currencyKey),
      lineOrigins: lineOriginsOf(r),
      lineDates: lineDatesOf(r),
      acceptedLines: acceptedLinesOf(r),
      missing: r.strings('missing'),
      lineCustomerCodes: lineCustomerCodesOf(r),
      customerCodesFrozen: r.isTrue('line_customer_code_frozen'),
    );
  }

  /// What an unfinished draft lacks, by the server's names (`line_1_unit_price`); the places follow [lines].
  final List<String> missing;

  final int revision;

  /// True for a confirmed (frozen) revision, false for the working draft.
  final bool confirmed;

  /// The version an edit of the working draft names; the server refuses a stale one.
  final int draftVersion;
  final DateTime orderedOn;

  /// The day the customer wants the goods or the work; null: none was asked.
  final DateTime? requestedOn;
  final String buyerReference;
  final String notes;
  final List<StandaloneLine> lines;

  /// What each line of a confirmed revision comes to (same order as [lines]).
  final List<QuoteLineAmounts> amounts;

  /// Null for a draft: its amounts exist only once the revision is confirmed.
  final QuoteTotals? totals;

  /// A newer revision was confirmed after this one.
  final bool superseded;

  /// The invoice line snapshots a confirmed revision froze; none for a draft.
  final List<InvoiceLine> frozen;

  /// #4712 -- the payment-term profile the revision names; null: the customer's.
  final String? paymentTermProfileId;

  /// The revision's header fields; a confirmed revision's are frozen with it.
  final CustomerOrderHeader header;

  /// The goods go to another country than the customer's, so the VAT, which stays the customer's, has to be checked.
  final bool taxPlaceWarning;

  /// What can be invoiced of the goods and what is missing; null without goods and from a server that does not say it.
  final GoodsAbroad? goodsAbroad;

  /// The currency every price of the revision is in, as the server states it (a server before that: its totals'
  /// currency); null: none is said, and the reader takes the business's.
  final String? currency;

  /// The quote line each line came from, by the line's identity (a confirmed revision's too); empty for an order not
  /// made from a quote.
  final Map<String, OrderLineOrigin> lineOrigins;

  /// The day wanted and the ship day of each line, by the line's identity; empty from a server before them.
  final Map<String, OrderLineDates> lineDates;

  /// The lines of a draft, by their identity, whose price the customer accepted: a save keeps it, whatever is configured
  /// by now, until another one is asked for.
  final Set<String> acceptedLines;

  /// What the customer calls the article of a line, by the line's identity; a line without a code is not named.
  final Map<String, LineCustomerCode> lineCustomerCodes;

  /// Whether those codes are the ones the confirmation froze; false: what the customer's codes say today.
  final bool customerCodesFrozen;
}
